#Requires -Version 7.4
function New-SnValidationSample {
    <#
    .SYNOPSIS
        Selects up to 25 resolved FactTicket rows for manual ServiceNow checks.

    .DESCRIPTION
        Prefers at least 3 tickets per priority when available, then fills to 25 with
        remaining resolved tickets (deterministic shuffle via Seed).

    .PARAMETER FactTickets
        Curated FactTicket rows.

    .PARAMETER Seed
        Random seed for reproducible sampling (default 42).

    .EXAMPLE
        New-SnValidationSample -FactTickets $facts
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$FactTickets = @(),

        [Parameter()]
        [int]$Seed = 42
    )

    $resolved = @($FactTickets | Where-Object { [int]$_.IsResolved -eq 1 })
    if ($resolved.Count -eq 0) {
        return @()
    }

    $rng = [System.Random]::new($Seed)
    $selected = [System.Collections.Generic.List[object]]::new()
    $selectedKeys = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )

    foreach ($priority in 1..5) {
        $pool = @($resolved | Where-Object { [int]$_.Priority -eq $priority })
        # Shuffle
        for ($i = $pool.Count - 1; $i -gt 0; $i--) {
            $j = $rng.Next(0, $i + 1)
            $tmp = $pool[$i]
            $pool[$i] = $pool[$j]
            $pool[$j] = $tmp
        }

        $take = [Math]::Min(3, $pool.Count)
        for ($k = 0; $k -lt $take; $k++) {
            $row = $pool[$k]
            $key = [string]$row.TicketKey
            if ($selectedKeys.Add($key)) {
                $selected.Add($row)
            }
        }
    }

    $remaining = @($resolved | Where-Object { -not $selectedKeys.Contains([string]$_.TicketKey) })
    for ($i = $remaining.Count - 1; $i -gt 0; $i--) {
        $j = $rng.Next(0, $i + 1)
        $tmp = $remaining[$i]
        $remaining[$i] = $remaining[$j]
        $remaining[$j] = $tmp
    }

    foreach ($row in $remaining) {
        if ($selected.Count -ge 25) { break }
        $key = [string]$row.TicketKey
        if ($selectedKeys.Add($key)) {
            $selected.Add($row)
        }
    }

    $sample = foreach ($row in @($selected | Select-Object -First 25)) {
        [pscustomobject]@{
            TicketNumber        = $row.TicketNumber
            TicketType          = $row.TicketType
            Priority            = $row.Priority
            OpenedAtET          = $row.OpenedAtET
            FirstResponseAtET   = $row.FirstResponseAtET
            FirstResponseSource = $row.FirstResponseSource
            EndAtET             = $row.EndAtET
            ResponseMin         = $row.ResponseMin
            ResolveMin          = $row.ResolveMin
            ResponseTargetMin   = $row.ResponseTargetMin
            ResolveTargetMin    = $row.ResolveTargetMin
            MetResponse         = $row.MetResponse
            MetResolve          = $row.MetResolve
        }
    }

    return @($sample)
}
