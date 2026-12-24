#Requires -Version 7.4
function Get-SnOpenedByKeepShortDescription {
    <#
    .SYNOPSIS
        Returns the short description phrase that keeps an otherwise excluded opener in scope.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [pscustomobject]$Settings
    )

    $default = 'BSP New Hire Equipment Request'
    if ($null -eq $Settings) {
        return $default
    }

    $prop = $Settings.PSObject.Properties['OpenedByExcludeKeepShortDescription']
    if ($null -eq $prop -or [string]::IsNullOrWhiteSpace([string]$prop.Value)) {
        return $default
    }

    return ([string]$prop.Value).Trim()
}
