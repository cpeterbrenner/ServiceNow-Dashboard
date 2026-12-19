#Requires -Version 7.4
function Get-SnChromeCookieSession {
    <#
    .SYNOPSIS
        Captures a Table API cookie session from a Chrome instance already signed in.

    .DESCRIPTION
        Reads cookies over Chrome DevTools from a browser started with
        --remote-debugging-port (the list.do login profile). Returns a session object
        for Get-SnTableRecords / Test-SnAccess. Cookie values are never written to
        logs. Does not open a second Chrome window.

    .PARAMETER InstanceUrl
        ServiceNow instance base URL.

    .PARAMETER DebugPort
        Chrome remote-debugging port from Request-SnChromeLogin.

    .PARAMETER ProfileDirectory
        Optional Chrome user-data-dir recorded on the session. Not deleted on disconnect.

    .PARAMETER TimeoutSec
        Seconds to wait for an authenticated session. Default 60.

    .PARAMETER PollSeconds
        Poll interval. Default 2.

    .EXAMPLE
        Get-SnChromeCookieSession -InstanceUrl $url -DebugPort $login.DebugPort
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$InstanceUrl,

        [Parameter(Mandatory)]
        [ValidateRange(1024, 65535)]
        [int]$DebugPort,

        [Parameter()]
        [string]$ProfileDirectory,

        [Parameter()]
        [ValidateRange(1, 3600)]
        [int]$TimeoutSec = 60,

        [Parameter()]
        [ValidateRange(1, 60)]
        [int]$PollSeconds = 2
    )

    $InstanceUrl = $InstanceUrl.Trim().TrimEnd('/')
    if ([string]::IsNullOrWhiteSpace($InstanceUrl) -or $InstanceUrl -match '<instance>') {
        throw 'InstanceUrl is not set. Replace the placeholder in config/settings.json.'
    }

    Write-SnLog -Level INFO -Message "Capturing Chrome SSO cookies for related-row extract (timeout ${TimeoutSec}s)."
    Write-Host 'Sign-in confirmed. Capturing the Chrome session, then starting the extract...' -ForegroundColor Cyan

    $deadline = [datetime]::UtcNow.AddSeconds($TimeoutSec)
    $debugWaitSec = [Math]::Min(20, $TimeoutSec)
    $debugDeadline = [datetime]::UtcNow.AddSeconds($debugWaitSec)
    $lastError = $null
    $sawDebugger = $false

    while ([datetime]::UtcNow -lt $deadline) {
        try {
            $targets = @(Get-SnChromeDebugTargets -DebugPort $DebugPort)
            $sawDebugger = $true
            $page = Select-SnChromePageTarget -Targets $targets -InstanceUrl $InstanceUrl
            $pageUrl = if ($null -ne $page) { [string]$page.url } else { $null }
            $cookies = @(Get-SnChromeCookies -DebugPort $DebugPort)
            $instanceCookies = @(Select-SnCookiesForInstance -InstanceUrl $InstanceUrl -Cookies $cookies)

            if (Test-SnBrowserSessionReady -InstanceUrl $InstanceUrl -PageUrl $pageUrl `
                    -Cookies $cookies -AllowApiProbe) {
                $cookieHeader = Format-SnCookieHeader -Cookies $instanceCookies
                if ([string]::IsNullOrWhiteSpace($cookieHeader)) {
                    $cookieHeader = Format-SnCookieHeader -Cookies $cookies
                }
                if ([string]::IsNullOrWhiteSpace($cookieHeader)) {
                    throw 'Authenticated session was detected but the Cookie header was empty.'
                }

                $userToken = Get-SnChromeUserToken -DebugPort $DebugPort -InstanceUrl $InstanceUrl
                if ([string]::IsNullOrWhiteSpace($userToken)) {
                    throw 'Authenticated cookies were found but the ServiceNow user token was not available yet.'
                }

                $nameSource = if ($instanceCookies.Count -gt 0) { $instanceCookies } else { $cookies }
                Write-SnLog -Level INFO -Message (
                    'Chrome cookie session ready for Table API related-row extract (cookieNames={0}; userToken=present).' -f
                    ((@($nameSource | ForEach-Object { [string]$_.name } | Where-Object { $_ } | Sort-Object -Unique) -join ','))
                )

                return [pscustomobject]@{
                    PSTypeName       = 'SnMetrics.BrowserSession'
                    InstanceUrl      = $InstanceUrl
                    CookieHeader     = $cookieHeader
                    CookieNames      = @($nameSource | ForEach-Object { [string]$_.name } | Where-Object { $_ } | Sort-Object -Unique)
                    UserToken        = $userToken
                    ChromeProcessId  = $null
                    ProfileDirectory = $ProfileDirectory
                    DebugPort        = $DebugPort
                    PageUrl          = $pageUrl
                    ConnectedAtUtc   = [datetime]::UtcNow.ToString('o')
                    OwnsChrome       = $false
                }
            }
        }
        catch {
            $lastError = $_.Exception.Message
            Write-SnLog -Level DEBUG -Message "Chrome cookie session poll: $lastError"
            if ($lastError -match "wasn't found|Method not found") {
                throw
            }
        }

        if (-not $sawDebugger -and [datetime]::UtcNow -ge $debugDeadline) {
            throw @"
Chrome remote debugging was not reachable on port $DebugPort.
Close Chrome windows that use the SnMetrics profile (%LOCALAPPDATA%\SnMetrics\ChromeProfile), then re-run extract so login can start with remote debugging.
"@
        }

        Start-Sleep -Seconds $PollSeconds
    }

    if (-not $sawDebugger) {
        throw @"
Chrome remote debugging was not reachable on port $DebugPort.
Close Chrome windows that use the SnMetrics profile (%LOCALAPPDATA%\SnMetrics\ChromeProfile), then re-run extract so login can start with remote debugging.
"@
    }

    $detail = if ([string]::IsNullOrWhiteSpace($lastError)) { '' } else { " Last error: $lastError" }
    throw "Timed out after ${TimeoutSec}s waiting to capture a Chrome cookie session for Table API related-row extract.$detail"
}
