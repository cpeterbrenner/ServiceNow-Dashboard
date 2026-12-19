#Requires -Version 7.4
function Request-SnChromeLogin {
    <#
    .SYNOPSIS
        Opens ServiceNow in Chrome so the user can sign in (KPI export pattern).

    .DESCRIPTION
        Starts Chrome with a dedicated --user-data-dir, remote debugging, and navigates to
        {InstanceUrl}/sp. Prompts the user to press Enter once the portal has loaded and they
        are signed in (same as Export-ServiceNowIncidents.ps1 / Export-ServiceNowRequestedItems.ps1).
        Does not capture passwords. Subsequent list.do CSV exports reuse the same profile.
        Get-SnChromeCookieSession reads the signed-in cookies for Table API related-row pulls.
        Close leftover Chrome windows that use this profile before extract so the debug port
        can bind.

    .PARAMETER InstanceUrl
        ServiceNow instance base URL.

    .PARAMETER ChromePath
        Optional chrome.exe path.

    .PARAMETER ProfileDirectory
        Chrome --user-data-dir. Defaults to %LOCALAPPDATA%\SnMetrics\ChromeProfile.

    .PARAMETER SkipPrompt
        Skip the Read-Host pause (tests / already signed in this run).

    .PARAMETER StartProcessCommand
        Test seam replacing Start-Process.

    .PARAMETER ReadHostCommand
        Test seam replacing Read-Host.

    .EXAMPLE
        Request-SnChromeLogin -InstanceUrl (Get-SnConfig).Settings.InstanceUrl
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$InstanceUrl,

        [Parameter()]
        [string]$ChromePath,

        [Parameter()]
        [string]$ProfileDirectory,

        [Parameter()]
        [switch]$SkipPrompt,

        [Parameter()]
        [scriptblock]$StartProcessCommand,

        [Parameter()]
        [scriptblock]$ReadHostCommand
    )

    $instance = $InstanceUrl.Trim().TrimEnd('/')
    if ([string]::IsNullOrWhiteSpace($instance) -or $instance -match '<instance>') {
        throw 'InstanceUrl is not set. Replace the placeholder in config/settings.json.'
    }

    $chromeExe = Resolve-SnChromePath -ChromePath $ChromePath

    if ([string]::IsNullOrWhiteSpace($ProfileDirectory)) {
        $ProfileDirectory = Join-Path $env:LOCALAPPDATA 'SnMetrics\ChromeProfile'
    }
    if (-not (Test-Path -LiteralPath $ProfileDirectory)) {
        New-Item -ItemType Directory -Path $ProfileDirectory -Force | Out-Null
    }

    $portalUrl = "$instance/sp"
    $debugPort = Get-SnFreeTcpPort
    $chromeArgs = @(
        "--remote-debugging-port=$debugPort"
        "--user-data-dir=$ProfileDirectory"
        '--no-first-run'
        '--no-default-browser-check'
        '--new-window'
        $portalUrl
    )

    Write-SnLog -Level INFO -Message "Opening ServiceNow portal in Chrome for interactive login ($portalUrl)"
    Write-Host "Opening ServiceNow in Chrome so you can sign in (skip if already signed in)..." -ForegroundColor Cyan

    if ($null -eq $StartProcessCommand) {
        $StartProcessCommand = {
            param($FilePath, $ArgumentList)
            Start-Process -FilePath $FilePath -ArgumentList $ArgumentList -PassThru
        }
    }

    # Discard pipeline output so callers receive only the ChromeLogin object
    # (Read-Host returns the typed line; under Set-StrictMode that would otherwise
    # make $login.ProfileDirectory fail with "property cannot be found").
    $started = & $StartProcessCommand $chromeExe $chromeArgs
    $chromeProcessId = $null
    if ($null -ne $started) {
        $startedItems = @($started)
        foreach ($item in $startedItems) {
            if ($null -ne $item -and $null -ne $item.PSObject.Properties['Id']) {
                $chromeProcessId = [int]$item.Id
                break
            }
        }
    }

    if (-not $SkipPrompt) {
        if ($null -eq $ReadHostCommand) {
            $ReadHostCommand = {
                param($Prompt)
                Read-Host $Prompt
            }
        }
        $null = & $ReadHostCommand 'Once the ServiceNow portal has loaded and you are signed in, press Enter to start the export'
    }

    return [pscustomobject]@{
        PSTypeName       = 'SnMetrics.ChromeLogin'
        InstanceUrl      = $instance
        ChromePath       = $chromeExe
        ProfileDirectory = $ProfileDirectory
        PortalUrl        = $portalUrl
        DebugPort        = $debugPort
        ChromeProcessId  = $chromeProcessId
        ConfirmedAtUtc   = [datetime]::UtcNow.ToString('o')
    }
}
