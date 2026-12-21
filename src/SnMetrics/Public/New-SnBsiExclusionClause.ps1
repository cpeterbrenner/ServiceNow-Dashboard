#Requires -Version 7.4
function New-SnBsiExclusionClause {
    <#
    .SYNOPSIS
        Builds the ServiceNow company exclusion clause for BSI and other excluded company names.

    .DESCRIPTION
        Sys_id style (default): ^companyNOT IN<ids>^ORcompanyISEMPTY for Table API.
        When -CompanyExcludePrefix or -CompanyExcludeContains is supplied, returns a compact
        name clause for list.do URLs (avoids multi-kilobyte NOT IN lists that Chrome/ServiceNow truncate).
        Prefix values become company.nameNOT LIKE<prefix>%. Contains values become
        company.nameNOT LIKE%<phrase>%. Empty company is kept with OR companyISEMPTY.

    .PARAMETER CompanySysIds
        Sys_ids of companies whose name matches an exclusion rule.

    .PARAMETER CompanyExcludePrefix
        When set, add the compact company.name NOT LIKE prefix clause.

    .PARAMETER CompanyExcludeContains
        Company-name phrases excluded when the company name contains them.

    .EXAMPLE
        New-SnBsiExclusionClause -CompanySysIds @('abc', 'def')

    .EXAMPLE
        New-SnBsiExclusionClause -CompanyExcludePrefix 'BSI' -CompanyExcludeContains @('M.C.F. Equipment')
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [string[]]$CompanySysIds,

        [Parameter()]
        [string]$CompanyExcludePrefix,

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [string[]]$CompanyExcludeContains
    )

    $nameParts = [System.Collections.Generic.List[string]]::new()
    if (-not [string]::IsNullOrWhiteSpace($CompanyExcludePrefix)) {
        $prefix = $CompanyExcludePrefix.Trim()
        if ($prefix -match '[%\^]') {
            throw "CompanyExcludePrefix '$prefix' contains characters that are not safe in a LIKE clause."
        }
        $nameParts.Add("company.nameNOT LIKE${prefix}%")
    }
    foreach ($phrase in @($CompanyExcludeContains)) {
        if ([string]::IsNullOrWhiteSpace($phrase)) { continue }
        $text = $phrase.Trim()
        if ($text -match '[%\^]') {
            throw "CompanyExcludeContains '$text' contains characters that are not safe in a LIKE clause."
        }
        $nameParts.Add("company.nameNOT LIKE%${text}%")
    }
    if ($nameParts.Count -gt 0) {
        return ('^' + ($nameParts -join '^') + '^ORcompanyISEMPTY')
    }

    $ids = @(
        $CompanySysIds |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
            Select-Object -Unique
    )

    if ($ids.Count -eq 0) {
        return ''
    }

    $list = $ids -join ','
    return "^companyNOT IN${list}^ORcompanyISEMPTY"
}
