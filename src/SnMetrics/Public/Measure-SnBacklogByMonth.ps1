#Requires -Version 7.4
function Measure-SnBacklogByMonth {
    <#
    .SYNOPSIS
        Counts tickets that were still in the backlog on an as-of date.

    .DESCRIPTION
        A ticket counts when it was opened on or before the as-of date and either
        its current state is still open, or it was resolved after the as-of date.
        Open state uses the same exclusion list as Open Backlog. Cancelled and
        closed-incomplete tickets are left out because they have no resolved
        EndDate. The as-of date is the earlier of the month end in context and
        the Backlog As Of Date used by the report.

    .PARAMETER Ticket
        Fact rows with OpenedDate, State, IsResolved, and EndDate.

    .PARAMETER AsOf
        Month-end or period as-of date.

    .EXAMPLE
        Measure-SnBacklogByMonth -Ticket $facts -AsOf ([datetime]'2026-11-30')
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Ticket,

        [Parameter(Mandatory)]
        [datetime]$AsOf
    )

    $closedStates = @(
        'Closed',
        'Resolved',
        'Closed Complete',
        'Fulfilled',
        'Closed Incomplete',
        'Closed Skipped',
        'Cancelled',
        'Canceled'
    )
    $asOfDate = $AsOf.Date
    $count = 0

    foreach ($row in $Ticket) {
        if ($null -eq $row) {
            continue
        }

        $openedText = [string]$row.OpenedDate
        if ([string]::IsNullOrWhiteSpace($openedText)) {
            continue
        }

        $opened = [datetime]::Parse($openedText, [cultureinfo]::InvariantCulture).Date
        if ($opened -gt $asOfDate) {
            continue
        }

        $state = [string]$row.State
        $stateOpen = $closedStates -notcontains $state
        $resolvedLater = $false
        $resolvedFlag = 0
        if ($null -ne $row.IsResolved -and [string]$row.IsResolved -ne '') {
            [void][int]::TryParse([string]$row.IsResolved, [ref]$resolvedFlag)
        }
        if ($resolvedFlag -eq 1 -and -not [string]::IsNullOrWhiteSpace([string]$row.EndDate)) {
            $endDate = [datetime]::Parse([string]$row.EndDate, [cultureinfo]::InvariantCulture).Date
            $resolvedLater = $endDate -gt $asOfDate
        }

        if ($stateOpen -or $resolvedLater) {
            $count++
        }
    }

    return $count
}
