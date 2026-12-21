#Requires -Version 7.4
function Get-SnCompanyExcludeContains {
    <#
    .SYNOPSIS
        Returns the configured company-name phrases that exclude a ticket when contained.

    .PARAMETER Settings
        Settings object that may include CompanyExcludeContains as a string or array.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Settings
    )

    if ($null -eq $Settings.PSObject.Properties['CompanyExcludeContains']) {
        return @()
    }

    $raw = $Settings.CompanyExcludeContains
    if ($null -eq $raw) {
        return @()
    }

    $values = @(
        @($raw) |
            ForEach-Object { [string]$_ } |
            ForEach-Object { $_.Trim() } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
    return [string[]]$values
}
