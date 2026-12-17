#Requires -Version 7.4
function Get-SnChromeLoginProfileDirectory {
    <#
    .SYNOPSIS
        Resolves ProfileDirectory from a Request-SnChromeLogin result under StrictMode.

    .DESCRIPTION
        Prefer Login.ProfileDirectory when present. If the login result was polluted
        with extra pipeline objects (for example a Read-Host string), select the
        object that carries ProfileDirectory. Falls back to the default SnMetrics
        Chrome profile path when nothing usable is found.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [object]$Login
    )

    $fallback = Join-Path $env:LOCALAPPDATA 'SnMetrics\ChromeProfile'

    if ($null -eq $Login) {
        return $fallback
    }

    $candidates = @($Login)
    foreach ($item in $candidates) {
        if ($null -eq $item) {
            continue
        }
        if ($null -ne $item.PSObject -and $null -ne $item.PSObject.Properties['ProfileDirectory']) {
            $value = [string]$item.ProfileDirectory
            if (-not [string]::IsNullOrWhiteSpace($value)) {
                return $value
            }
        }
    }

    return $fallback
}
