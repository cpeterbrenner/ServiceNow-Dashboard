#Requires -Version 7.4
function New-SnBsiExclusionClause {
    <#
    .SYNOPSIS
        Builds the ServiceNow company exclusion clause for BSI (or configured prefix).

    .DESCRIPTION
        Given excluded company sys_ids, returns
        ^companyNOT IN&lt;ids&gt;^ORcompanyISEMPTY. When no ids are supplied, returns
        an empty string so the clause is omitted from ticket queries.

    .PARAMETER CompanySysIds
        Sys_ids of companies whose name starts with CompanyExcludePrefix.

    .EXAMPLE
        New-SnBsiExclusionClause -CompanySysIds @('abc', 'def')
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [string[]]$CompanySysIds
    )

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
