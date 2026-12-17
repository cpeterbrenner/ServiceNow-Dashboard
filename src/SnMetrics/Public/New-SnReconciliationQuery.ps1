#Requires -Version 7.4
function New-SnReconciliationQuery {
    <#
    .SYNOPSIS
        Builds a reconciliation query for opened or resolved tickets in one month.

    .DESCRIPTION
        Uses the same service_offering and optional BSI clause as extract.
        Opened: opened_at in [Start, End).
        Resolved: incidents use resolved_at + resolved/closed states; requests use
        closed_at + closed-complete states.
        -StateStyle Value (default) uses Table API choice values (6/7, 3).
        -StateStyle Display uses list.do labels (Closed/Resolved, Closed Complete).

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

    .PARAMETER StateStyle
        Value for Aggregate/Table API; Display for list.do CSV exports.

    .EXAMPLE
        New-SnReconciliationQuery -Table incident -Metric Opened -ServiceOfferingName 'AAES North America User IT Workplace' -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01'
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
        [string]$BsiClause = '',

        [Parameter()]
        [ValidateSet('Value', 'Display')]
        [string]$StateStyle = 'Value'
    )

    $offering = "service_offering.name=$ServiceOfferingName"
    $startJs = "javascript:gs.dateGenerate('$MonthStartDate','00:00:00')"
    $endJs = "javascript:gs.dateGenerate('$MonthEndExclusiveDate','00:00:00')"

    if ($Metric -eq 'Opened') {
        $query = "$offering^opened_at>=$startJs^opened_at<$endJs"
    }
    elseif ($Table -eq 'incident') {
        $statePart = if ($StateStyle -eq 'Display') {
            'stateINClosed,Resolved'
        }
        else {
            'stateIN6,7'
        }
        $query = "$offering^$statePart^resolved_at>=$startJs^resolved_at<$endJs"
    }
    else {
        if ($StateStyle -eq 'Display') {
            # NQ keeps closed_at bounds on both Closed Complete and Fulfilled branches.
            $query = (
                "$offering^state=Closed Complete^closed_at>=$startJs^closed_at<$endJs" +
                "^NQ$offering^state=Fulfilled^closed_at>=$startJs^closed_at<$endJs"
            )
        }
        else {
            $query = "$offering^state=3^closed_at>=$startJs^closed_at<$endJs"
        }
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
