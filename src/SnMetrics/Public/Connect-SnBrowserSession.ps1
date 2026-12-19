#Requires -Version 7.4
function Connect-SnBrowserSession {
    <#
    .SYNOPSIS
        Opens Chrome to ServiceNow, waits for interactive login, and returns a cookie session.

    .DESCRIPTION
        Starts Google Chrome with a temporary profile and remote debugging enabled, navigates
        to InstanceUrl, then polls until the page is on the instance (not a login page) and
        session cookies are present. Cookie values are never written to logs. Use the returned
        session with Invoke-SnExtract / Test-SnAccess / Get-SnTableRecords instead of Basic auth.

    .PARAMETER InstanceUrl
        ServiceNow instance base URL. Defaults to settings.InstanceUrl.

    .PARAMETER ConfigRoot
        Optional config folder when resolving settings.

    .PARAMETER Settings
        Optional settings object (skips Get-SnConfig when InstanceUrl is also provided).

    .PARAMETER TimeoutSec
        Maximum seconds to wait for login. Defaults to settings.BrowserLoginTimeoutSec or 300.

    .PARAMETER PollSeconds
        Poll interval while waiting. Defaults to settings.BrowserLoginPollSeconds or 2.

    .PARAMETER ChromePath
        Optional explicit path to chrome.exe.

    .PARAMETER DebugPort
        Optional remote-debugging port. Defaults to an unused local port.

    .EXAMPLE
        $session = Connect-SnBrowserSession
        Test-SnAccess -Session $session
        Disconnect-SnBrowserSession -Session $session
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [string]$InstanceUrl,

        [Parameter()]
        [string]$ConfigRoot,

        [Parameter()]
        [pscustomobject]$Settings,

        [Parameter()]
        [ValidateRange(1, 3600)]
        [int]$TimeoutSec,

        [Parameter()]
        [ValidateRange(1, 60)]
        [int]$PollSeconds,

        [Parameter()]
        [string]$ChromePath,

        [Parameter()]
        [ValidateRange(1024, 65535)]
        [int]$DebugPort
    )

    if ($null -eq $Settings -or [string]::IsNullOrWhiteSpace($InstanceUrl)) {
        $configParams = @{}
        if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
            $configParams['ConfigRoot'] = $ConfigRoot
        }
        $config = Get-SnConfig @configParams
        if ($null -eq $Settings) {
            $Settings = $config.Settings
        }
        if ([string]::IsNullOrWhiteSpace($InstanceUrl)) {
            $InstanceUrl = [string]$Settings.InstanceUrl
        }
    }

    $InstanceUrl = $InstanceUrl.TrimEnd('/')
    if ([string]::IsNullOrWhiteSpace($InstanceUrl) -or $InstanceUrl -match '<instance>') {
        throw 'settings.InstanceUrl is not set. Replace the placeholder in config/settings.json.'
    }

    if (-not $PSBoundParameters.ContainsKey('TimeoutSec') -or $TimeoutSec -le 0) {
        if ($null -ne $Settings.PSObject.Properties['BrowserLoginTimeoutSec'] -and
            [int]$Settings.BrowserLoginTimeoutSec -gt 0) {
            $TimeoutSec = [int]$Settings.BrowserLoginTimeoutSec
        }
        else {
            $TimeoutSec = 300
        }
    }

    if (-not $PSBoundParameters.ContainsKey('PollSeconds') -or $PollSeconds -le 0) {
        if ($null -ne $Settings.PSObject.Properties['BrowserLoginPollSeconds'] -and
            [int]$Settings.BrowserLoginPollSeconds -gt 0) {
            $PollSeconds = [int]$Settings.BrowserLoginPollSeconds
        }
        else {
            $PollSeconds = 2
        }
    }

    if (-not $PSBoundParameters.ContainsKey('DebugPort') -or $DebugPort -le 0) {
        $DebugPort = Get-SnFreeTcpPort
    }

    $chromeExe = Resolve-SnChromePath -ChromePath $ChromePath
    $profileDir = Join-Path ([System.IO.Path]::GetTempPath()) ("SnMetrics-Chrome-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $profileDir -Force | Out-Null

    $chromeArgs = @(
        "--remote-debugging-port=$DebugPort"
        "--user-data-dir=$profileDir"
        '--no-first-run'
        '--no-default-browser-check'
        '--new-window'
        $InstanceUrl
    )

    Write-SnLog -Level INFO -Message "Opening Chrome for interactive ServiceNow login ($InstanceUrl). Complete sign-in in the browser window."
    Write-Host "A Chrome window opened for ServiceNow. Log in (SSO/MFA as needed). Waiting up to ${TimeoutSec}s..." -ForegroundColor Cyan

    $proc = Start-Process -FilePath $chromeExe -ArgumentList $chromeArgs -PassThru
    $session = $null
    $ready = $false

    try {
        $deadline = [datetime]::UtcNow.AddSeconds($TimeoutSec)
        while ([datetime]::UtcNow -lt $deadline) {
            if ($proc.HasExited) {
                throw 'Chrome closed before ServiceNow login completed. Re-run and keep the window open until login finishes.'
            }

            try {
                $targets = Get-SnChromeDebugTargets -DebugPort $DebugPort
                $page = Select-SnChromePageTarget -Targets $targets -InstanceUrl $InstanceUrl
                if ($null -ne $page) {
                    $cookies = @(Get-SnChromeCookies -DebugPort $DebugPort)
                    $instanceCookies = @(Select-SnCookiesForInstance -InstanceUrl $InstanceUrl -Cookies $cookies)
                    if (Test-SnBrowserSessionReady -InstanceUrl $InstanceUrl -PageUrl ([string]$page.url) `
                            -Cookies $cookies -AllowApiProbe) {
                        $cookieHeader = Format-SnCookieHeader -Cookies $instanceCookies
                        if ([string]::IsNullOrWhiteSpace($cookieHeader)) {
                            # Fall back to all cookies if domain filter was empty but readiness passed.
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
                        $session = [pscustomobject]@{
                            PSTypeName       = 'SnMetrics.BrowserSession'
                            InstanceUrl      = $InstanceUrl
                            CookieHeader     = $cookieHeader
                            CookieNames      = @($nameSource | ForEach-Object { [string]$_.name } | Where-Object { $_ } | Sort-Object -Unique)
                            UserToken        = $userToken
                            ChromeProcessId  = $proc.Id
                            ProfileDirectory = $profileDir
                            DebugPort        = $DebugPort
                            PageUrl          = [string]$page.url
                            ConnectedAtUtc   = [datetime]::UtcNow.ToString('o')
                            OwnsChrome       = $true
                        }
                        $ready = $true
                        break
                    }
                }
            }
            catch {
                # Debugger may not be ready yet; keep polling until timeout.
                Write-SnLog -Level DEBUG -Message "Browser session poll: $($_.Exception.Message)"
            }

            Start-Sleep -Seconds $PollSeconds
        }

        if (-not $ready) {
            throw @"
Timed out after ${TimeoutSec}s waiting for an authenticated ServiceNow session in Chrome.
Log in until you reach the instance home/nav page (not a login or SSO page), then re-run.
"@
        }

        Write-SnLog -Level INFO -Message ("Browser session ready (cookieNames={0}; page on instance host)." -f ($session.CookieNames -join ','))
        Write-Host 'ServiceNow login detected. Continuing with the authenticated browser session.' -ForegroundColor Green
        return $session
    }
    catch {
        if ($null -eq $session) {
            Stop-SnChromeProcess -Process $proc
            Remove-SnChromeProfileDirectory -ProfileDirectory $profileDir
        }
        throw
    }
}

function Disconnect-SnBrowserSession {
    <#
    .SYNOPSIS
        Closes a Chrome session started by Connect-SnBrowserSession and clears cookie material.

    .PARAMETER Session
        Session object returned by Connect-SnBrowserSession.

    .EXAMPLE
        Disconnect-SnBrowserSession -Session $session
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Session
    )

    if ($null -eq $Session) {
        return
    }

    $ownsChrome = $true
    if ($null -ne $Session.PSObject.Properties['OwnsChrome']) {
        $ownsChrome = [bool]$Session.OwnsChrome
    }

    if ($ownsChrome -and $null -ne $Session.PSObject.Properties['ChromeProcessId'] -and $Session.ChromeProcessId) {
        try {
            $proc = Get-Process -Id ([int]$Session.ChromeProcessId) -ErrorAction SilentlyContinue
            if ($null -ne $proc) {
                Stop-SnChromeProcess -Process $proc
            }
        }
        catch {
            Write-SnLog -Level WARN -Message "Could not stop Chrome process $($Session.ChromeProcessId)."
        }
    }

    if ($ownsChrome -and $null -ne $Session.PSObject.Properties['ProfileDirectory'] -and
        -not [string]::IsNullOrWhiteSpace([string]$Session.ProfileDirectory)) {
        Remove-SnChromeProfileDirectory -ProfileDirectory ([string]$Session.ProfileDirectory)
    }

    if ($null -ne $Session.PSObject.Properties['CookieHeader']) {
        $Session.CookieHeader = $null
    }

    if ($null -ne $Session.PSObject.Properties['UserToken']) {
        $Session.UserToken = $null
    }

    Write-SnLog -Level INFO -Message 'Disconnected ServiceNow browser session.'
}

function Get-SnChromeDebugTargets {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [int]$DebugPort
    )

    $uri = "http://127.0.0.1:$DebugPort/json/list"
    # Invoke-RestMethod can emit a JSON array as one nested Object[]. Parse the raw
    # body so each Chrome target stays a separate object.
    $response = Invoke-WebRequest -Uri $uri -Method GET -TimeoutSec 5
    $parsed = $response.Content | ConvertFrom-Json
    $targets = [System.Collections.Generic.List[object]]::new()
    foreach ($item in @($parsed)) {
        if ($item -is [System.Array]) {
            foreach ($inner in @($item)) {
                $targets.Add($inner)
            }
        }
        else {
            $targets.Add($item)
        }
    }

    return @($targets)
}

function Select-SnChromePageTarget {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [object[]]$Targets,

        [Parameter(Mandatory)]
        [string]$InstanceUrl
    )

    $instanceHost = ([Uri]$InstanceUrl).Host
    $pages = @($Targets | Where-Object {
            $_.type -eq 'page' -and -not [string]::IsNullOrWhiteSpace([string]$_.webSocketDebuggerUrl)
        })

    $onInstance = @($pages | Where-Object {
            try {
                ([Uri]$_.url).Host -eq $instanceHost
            }
            catch {
                $false
            }
        })

    if ($onInstance.Count -gt 0) {
        return $onInstance[0]
    }

    if ($pages.Count -gt 0) {
        return $pages[0]
    }

    return $null
}

function Get-SnChromeCookies {
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [int]$DebugPort
    )

    $version = Invoke-RestMethod -Uri "http://127.0.0.1:$DebugPort/json/version" -Method GET -TimeoutSec 5
    $wsUrl = [string]$version.webSocketDebuggerUrl
    if ([string]::IsNullOrWhiteSpace($wsUrl)) {
        throw 'Chrome DevTools browser WebSocket URL was empty.'
    }

    # Chrome 111+ browser-target websockets no longer expose Network.getAllCookies.
    # Storage.getCookies is the current browser-level cookie command.
    $result = $null
    try {
        $result = Invoke-SnCdpCommand -WebSocketUrl $wsUrl -Method 'Storage.getCookies' -TimeoutSec 15
    }
    catch {
        $message = [string]$_.Exception.Message
        if ($message -notmatch "wasn't found|Method not found|-32601") {
            throw
        }
        $result = Invoke-SnCdpCommand -WebSocketUrl $wsUrl -Method 'Network.getAllCookies' -TimeoutSec 15
    }

    if ($null -eq $result) {
        return @()
    }

    $cookieProp = $result.PSObject.Properties['cookies']
    if ($null -eq $cookieProp -or $null -eq $cookieProp.Value) {
        return @()
    }

    return @($cookieProp.Value)
}

function Get-SnChromeUserToken {
    <#
    .SYNOPSIS
        Reads the ServiceNow CSRF user token from a signed-in Chrome page.
    .DESCRIPTION
        Evaluates window.g_ck on the instance page. Never logs the token value.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [int]$DebugPort,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$InstanceUrl
    )

    $targets = @(Get-SnChromeDebugTargets -DebugPort $DebugPort)
    $page = Select-SnChromePageTarget -Targets $targets -InstanceUrl $InstanceUrl
    if ($null -eq $page -or [string]::IsNullOrWhiteSpace([string]$page.webSocketDebuggerUrl)) {
        return $null
    }

    $instanceHost = ([Uri]$InstanceUrl).Host
    try {
        if (([Uri][string]$page.url).Host -ne $instanceHost) {
            return $null
        }
    }
    catch {
        return $null
    }

    $eval = Invoke-SnCdpCommand -WebSocketUrl ([string]$page.webSocketDebuggerUrl) -Method 'Runtime.evaluate' -Params @{
        expression    = 'window.g_ck || (window.NOW && (NOW.g_ck || NOW.user_token)) || ""'
        returnByValue = $true
    } -TimeoutSec 10

    $token = $null
    if ($null -ne $eval -and $null -ne $eval.PSObject.Properties['result'] -and
        $null -ne $eval.result.PSObject.Properties['value']) {
        $token = [string]$eval.result.value
    }

    if ([string]::IsNullOrWhiteSpace($token)) {
        return $null
    }

    return $token
}

function Stop-SnChromeProcess {
    [CmdletBinding()]
    param(
        [Parameter()]
        [object]$Process
    )

    if ($null -eq $Process) {
        return
    }

    $processId = $null
    try {
        $processId = [int]$Process.Id
    }
    catch {
        return
    }

    try {
        $hasExited = $false
        if ($null -ne $Process.PSObject.Properties['HasExited']) {
            $hasExited = [bool]$Process.HasExited
        }

        if (-not $hasExited -and $Process -is [System.Diagnostics.Process]) {
            $Process.CloseMainWindow() | Out-Null
            if (-not $Process.WaitForExit(3000)) {
                Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
            }
            return
        }

        if (-not $hasExited) {
            Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
        }
    }
    catch {
        try {
            Stop-Process -Id $processId -Force -ErrorAction SilentlyContinue
        }
        catch {
            # Ignore cleanup failures.
        }
    }
}

function Remove-SnChromeProfileDirectory {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ProfileDirectory
    )

    if ([string]::IsNullOrWhiteSpace($ProfileDirectory) -or -not (Test-Path -LiteralPath $ProfileDirectory)) {
        return
    }

    try {
        Start-Sleep -Milliseconds 400
        Remove-Item -LiteralPath $ProfileDirectory -Recurse -Force -ErrorAction Stop
    }
    catch {
        Write-SnLog -Level WARN -Message "Could not remove temp Chrome profile directory (will remain under TEMP)."
    }
}
