#Requires -Version 7.4
function Get-SnOpenedByExcludeName {
    <#
    .SYNOPSIS
        Returns the opened_by display name excluded from extract and transform.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [pscustomobject]$Settings
    )

    $default = 'Guest Guest'
    if ($null -eq $Settings) {
        return $default
    }

    $prop = $Settings.PSObject.Properties['OpenedByExcludeName']
    if ($null -eq $prop -or [string]::IsNullOrWhiteSpace([string]$prop.Value)) {
        return $default
    }

    return ([string]$prop.Value).Trim()
}
