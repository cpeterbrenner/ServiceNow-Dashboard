#Requires -Version 7.4
function Get-SnReconciliationMonths {
    <#
    .SYNOPSIS
        Returns the last N full calendar months (UTC) as month windows.

    .DESCRIPTION
        Excludes the current partial month. Each window has MonthKey (yyyy-MM),
        StartUtc (first day 00:00:00), EndUtcExclusive (first day of next month),
        and StartDate / EndDateExclusive as yyyy-MM-dd strings for FactTicket filters.

    .PARAMETER MonthCount
        Number of full months (default 6).

    .PARAMETER AsOfUtc
        Reference "now" (defaults to current UTC).

    .EXAMPLE
        Get-SnReconciliationMonths -MonthCount 6 -AsOfUtc ([datetime]'2026-12-16T12:00:00Z')
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [ValidateRange(1, 24)]
        [int]$MonthCount = 6,

        [Parameter()]
        [datetime]$AsOfUtc = [datetime]::UtcNow
    )

    $asOf = $AsOfUtc.ToUniversalTime()
    # First day of the current month (UTC), then walk back MonthCount full months.
    $cursor = [datetime]::new($asOf.Year, $asOf.Month, 1, 0, 0, 0, [DateTimeKind]::Utc)

    $months = [System.Collections.Generic.List[object]]::new()
    for ($i = 0; $i -lt $MonthCount; $i++) {
        $endExclusive = $cursor
        $start = $cursor.AddMonths(-1)
        $months.Add([pscustomobject]@{
                MonthKey          = $start.ToString('yyyy-MM', [System.Globalization.CultureInfo]::InvariantCulture)
                StartUtc          = $start
                EndUtcExclusive   = $endExclusive
                StartDate         = $start.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
                EndDateExclusive  = $endExclusive.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
            })
        $cursor = $start
    }

    # Oldest → newest for readable reports.
    return @($months | Sort-Object { $_.StartUtc })
}
