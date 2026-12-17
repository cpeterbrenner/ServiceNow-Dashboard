#Requires -Version 7.4
function New-SnBsiExclusionClause {
    <#
    .SYNOPSIS
        Builds the ServiceNow company exclusion clause for BSI (or configured prefix).

    .DESCRIPTION
        Sys_id style (default): ^companyNOT IN&lt;ids&gt;^ORcompanyISEMPTY for Table API.
        When -CompanyExcludePrefix is supplied, returns a compact name-prefix clause
        ^company.nameNOT LIKE&lt;prefix&gt;%^ORcompanyISEMPTY for list.do URLs (avoids
        multi-kilobyte NOT IN lists that Chrome/ServiceNow truncate).

    .PARAMETER CompanySysIds
        Sys_ids of companies whose name starts with CompanyExcludePrefix.

    .PARAMETER CompanyExcludePrefix
        When set, build the compact company.name NOT LIKE clause instead of NOT IN.

    .EXAMPLE
        New-SnBsiExclusionClause -CompanySysIds @('abc', 'def')

    .EXAMPLE
        New-SnBsiExclusionClause -CompanyExcludePrefix 'BSI'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [string[]]$CompanySysIds,

        [Parameter()]
        [string]$CompanyExcludePrefix
    )

    if (-not [string]::IsNullOrWhiteSpace($CompanyExcludePrefix)) {
        $prefix = $CompanyExcludePrefix.Trim()
        if ($prefix -match '[%\^]') {
            throw "CompanyExcludePrefix '$prefix' contains characters that are not safe in a LIKE clause."
        }
        return "^company.nameNOT LIKE${prefix}%^ORcompanyISEMPTY"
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
