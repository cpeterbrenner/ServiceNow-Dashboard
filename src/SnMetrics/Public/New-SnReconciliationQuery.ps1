#Requires -Version 7.4
function New-SnReconciliationQuery {
    <#
    .SYNOPSIS
        Builds a reconciliation query for opened or resolved tickets in one month.

    .DESCRIPTION
        Uses the same service_offering and optional BSI / opened_by clauses as extract.
        Opened: opened_at in [Start, End).
        Resolved: incidents use resolved_at + resolved/closed states; requests use
        closed_at + closed-complete states. When -OpenedSinceDate is set (extract
        HistoryMonths floor), Resolved also requires opened_at on or after that date
        so API counts match FactTicket retention.
        Encoded queries require choice values (stateIN6,7 / state=3), not labels.
        Month bound times default to 00:00:00; pass UTC clock times that correspond
        to Eastern midnights so API windows match Fact OpenedDate/EndDate.

    .PARAMETER Table
        incident or sc_req_item.

    .PARAMETER Metric
        Opened or Resolved.

    .PARAMETER ServiceOfferingName
        Exact service_offering.name value.

    .PARAMETER MonthStartDate
        Month start as yyyy-MM-dd for gs.dateGenerate.

    .PARAMETER MonthEndExclusiveDate
        First day of the next month as yyyy-MM-dd.

    .PARAMETER MonthStartTime
        Time part for the start bound (HH:mm:ss). Default 00:00:00.

    .PARAMETER MonthEndExclusiveTime
        Time part for the end bound (HH:mm:ss). Default 00:00:00.

    .PARAMETER OpenedSinceDate
        Optional yyyy-MM-dd floor for Resolved (matches extract HistoryMonths).

    .PARAMETER BsiClause
        Optional clause from New-SnBsiExclusionClause.

    .PARAMETER OpenedByClause
        Optional clause from New-SnOpenedByExclusionClause.

    .PARAMETER StateStyle
        Retained for callers; both Value and Display use numeric state codes.

    .EXAMPLE
        New-SnReconciliationQuery -Table incident -Metric Opened -ServiceOfferingName 'AAES North America User IT Workplace' -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01' -MonthStartTime '04:00:00' -MonthEndExclusiveTime '04:00:00'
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
        [ValidatePattern('^\d{2}:\d{2}:\d{2}$')]
        [string]$MonthStartTime = '00:00:00',

        [Parameter()]
        [ValidatePattern('^\d{2}:\d{2}:\d{2}$')]
        [string]$MonthEndExclusiveTime = '00:00:00',

        [Parameter()]
        [ValidatePattern('^\d{4}-\d{2}-\d{2}$')]
        [string]$OpenedSinceDate,

        [Parameter()]
        [string]$BsiClause = '',

        [Parameter()]
        [string]$OpenedByClause = '',

        [Parameter()]
        [ValidateSet('Value', 'Display')]
        [string]$StateStyle = 'Value'
    )

    $null = $StateStyle
    $offering = "service_offering.name=$ServiceOfferingName"
    $startJs = "javascript:gs.dateGenerate('$MonthStartDate','$MonthStartTime')"
    $endJs = "javascript:gs.dateGenerate('$MonthEndExclusiveDate','$MonthEndExclusiveTime')"

    if ($Metric -eq 'Opened') {
        $query = "$offering^opened_at>=$startJs^opened_at<$endJs"
    }
    elseif ($Table -eq 'incident') {
        # Choice values only — display labels (Closed/Resolved) return zero rows in list.do.
        $query = "$offering^stateIN6,7^resolved_at>=$startJs^resolved_at<$endJs"
    }
    else {
        $query = "$offering^state=3^closed_at>=$startJs^closed_at<$endJs"
    }

    if ($Metric -eq 'Resolved' -and -not [string]::IsNullOrWhiteSpace($OpenedSinceDate)) {
        $openedSinceJs = "javascript:gs.dateGenerate('$OpenedSinceDate','00:00:00')"
        $query = "$query^opened_at>=$openedSinceJs"
    }

    if (-not [string]::IsNullOrWhiteSpace($BsiClause)) {
        $clause = $BsiClause.Trim()
        if (-not $clause.StartsWith('^')) {
            $clause = "^$clause"
        }
        $query = "$query$clause"
    }

    if (-not [string]::IsNullOrWhiteSpace($OpenedByClause)) {
        $clause = $OpenedByClause.Trim()
        if (-not $clause.StartsWith('^')) {
            $clause = "^$clause"
        }
        $query = "$query$clause"
    }

    return $query
}
