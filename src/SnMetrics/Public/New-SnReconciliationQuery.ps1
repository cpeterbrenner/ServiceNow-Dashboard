#Requires -Version 7.4
function New-SnReconciliationQuery {
    <#
    .SYNOPSIS
        Builds an Aggregate API query for opened or resolved tickets in one month.

    .DESCRIPTION
        Uses the same service_offering and optional BSI clause as extract.
        Opened: opened_at in [Start, End).
        Resolved: incidents use resolved_at + stateIN6,7; requests use closed_at + state=3.

    .PARAMETER Table
        incident or sc_req_item.

    .PARAMETER Metric
        Opened or Resolved.

    .PARAMETER ServiceOfferingName
        Exact service_offering.name value.

    .PARAMETER MonthStartDate
        Month start as yyyy-MM-dd (UTC calendar day for gs.dateGenerate).

    .PARAMETER MonthEndExclusiveDate
        First day of the next month as yyyy-MM-dd.

    .PARAMETER BsiClause
        Optional clause from New-SnBsiExclusionClause.

    .EXAMPLE
        New-SnReconciliationQuery -Table incident -Metric Opened -ServiceOfferingName 'AAES North American IT Workspace' -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('incident', 'sc_req_item')]
        [string]$Table,

        [Parameter(Mandatory)]
        [ValidateSet('Opened', 'Resolved')]
        [string]$Metric,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceOfferingName,

        [Parameter(Mandatory)]
        [ValidatePattern('^\d{4}-\d{2}-\d{2}$')]
        [string]$MonthStartDate,

        [Parameter(Mandatory)]
        [ValidatePattern('^\d{4}-\d{2}-\d{2}$')]
        [string]$MonthEndExclusiveDate,

        [Parameter()]
        [string]$BsiClause = ''
    )

    $offering = "service_offering.name=$ServiceOfferingName"
    $startJs = "javascript:gs.dateGenerate('$MonthStartDate','00:00:00')"
    $endJs = "javascript:gs.dateGenerate('$MonthEndExclusiveDate','00:00:00')"

    if ($Metric -eq 'Opened') {
        $query = "$offering^opened_at>=$startJs^opened_at<$endJs"
    }
    elseif ($Table -eq 'incident') {
        $query = "$offering^stateIN6,7^resolved_at>=$startJs^resolved_at<$endJs"
    }
    else {
        $query = "$offering^state=3^closed_at>=$startJs^closed_at<$endJs"
    }

    if (-not [string]::IsNullOrWhiteSpace($BsiClause)) {
        $clause = $BsiClause.Trim()
        if (-not $clause.StartsWith('^')) {
            $clause = "^$clause"
        }
        $query = "$query$clause"
    }

    return $query
}
