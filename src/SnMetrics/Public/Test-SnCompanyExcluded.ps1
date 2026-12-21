#Requires -Version 7.4
function Test-SnCompanyExcluded {
    <#
    .SYNOPSIS
        Returns whether a company name is excluded from dashboard scope.

    .DESCRIPTION
        Empty company names are kept. A company is excluded when its name starts
        with CompanyExcludePrefix (BSI) or contains any CompanyExcludeContains
        value (M.C.F. Equipment). Comparisons are case-insensitive.

    .PARAMETER CompanyName
        company.name from the ticket row.

    .PARAMETER Settings
        Settings with CompanyExcludePrefix and optional CompanyExcludeContains.

    .EXAMPLE
        Test-SnCompanyExcluded -CompanyName 'BSI Holdings' -Settings $settings
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$CompanyName,

        [Parameter(Mandatory)]
        [pscustomobject]$Settings
    )

    if ([string]::IsNullOrWhiteSpace($CompanyName)) {
        return $false
    }

    $prefix = [string]$Settings.CompanyExcludePrefix
    if ([string]::IsNullOrWhiteSpace($prefix)) {
        $prefix = 'BSI'
    }
    if ($CompanyName.StartsWith($prefix.Trim(), [System.StringComparison]::OrdinalIgnoreCase)) {
        return $true
    }

    foreach ($phrase in @(Get-SnCompanyExcludeContains -Settings $Settings)) {
        if ($CompanyName.IndexOf($phrase, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
            return $true
        }
    }

    return $false
}
