#Requires -Version 7.4
function Measure-SnCountDifference {
    <#
    .SYNOPSIS
        Compares an Aggregate API count to a FactTicket count and applies the 1% rule.

    .DESCRIPTION
        DiffPct = 0 when both counts are 0; otherwise abs(Api - Fact) / max(Api, Fact) * 100.
        Status is FAIL when DiffPct is greater than MaxDiffPercent (default 1).

    .PARAMETER ApiCount
        Count from ServiceNow Aggregate API.

    .PARAMETER FactCount
        Count from FactTicket.csv.

    .PARAMETER MaxDiffPercent
        Failure threshold (default 1).

    .EXAMPLE
        Measure-SnCountDifference -ApiCount 100 -FactCount 99
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateRange(0, [int]::MaxValue)]
        [int]$ApiCount,

        [Parameter(Mandatory)]
        [ValidateRange(0, [int]::MaxValue)]
        [int]$FactCount,

        [Parameter()]
        [ValidateRange(0, 100)]
        [double]$MaxDiffPercent = 1.0
    )

    $diffAbs = [Math]::Abs($ApiCount - $FactCount)
    $denom = [Math]::Max($ApiCount, $FactCount)
    $diffPct = if ($denom -eq 0) { 0.0 } else { (100.0 * $diffAbs / $denom) }
    $status = if ($diffPct -gt $MaxDiffPercent) { 'FAIL' } else { 'PASS' }

    [pscustomobject]@{
        ApiCount  = $ApiCount
        FactCount = $FactCount
        DiffAbs   = $diffAbs
        DiffPct   = [Math]::Round($diffPct, 4)
        Status    = $status
    }
}
