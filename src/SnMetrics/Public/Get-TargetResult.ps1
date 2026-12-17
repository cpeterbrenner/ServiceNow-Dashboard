#Requires -Version 7.4
function Get-TargetResult {
    <#
    .SYNOPSIS
        Looks up response/resolve targets and computes minutes and met flags.

    .DESCRIPTION
        Finds the targets.csv row by TicketType and Priority. ResponseMin and ResolveMin
        use each row's ResponseClock / ResolveClock (Business or Calendar). MetResponse
        and MetResolve are 1 within target, 0 over target, and blank when not yet known
        (open and still within the resolve target). Open tickets also get
        ResolveVsTargetPct (percent of resolve target used as of AsOfUtc).

    .PARAMETER TicketType
        Incident or Request.

    .PARAMETER Priority
        Priority 1–5.

    .PARAMETER OpenedAtUtc
        opened_at (UTC).

    .PARAMETER FirstResponseAtUtc
        First response timestamp (UTC).

    .PARAMETER EndAtUtc
        resolved_at / closed_at (UTC); blank for open tickets.

    .PARAMETER IsResolved
        Whether the ticket is resolved for compliance timing.

    .PARAMETER IsOpen
        Whether the ticket is still open.

    .PARAMETER Targets
        targets.csv rows.

    .PARAMETER Holidays
        Holiday list for business-minute clocks.

    .PARAMETER Settings
        Pipeline settings.

    .PARAMETER AsOfUtc
        Run time for open-ticket percent-of-target.

    .EXAMPLE
        Get-TargetResult -TicketType Incident -Priority 2 -OpenedAtUtc $o -FirstResponseAtUtc $fr -EndAtUtc $e -IsResolved 1 -IsOpen 0 -Targets $t -Holidays $h -Settings $s
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Incident', 'Request')]
        [string]$TicketType,

        [Parameter(Mandatory)]
        [ValidateRange(1, 5)]
        [int]$Priority,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$OpenedAtUtc,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$FirstResponseAtUtc,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$EndAtUtc,

        [Parameter()]
        [int]$IsResolved = 0,

        [Parameter()]
        [int]$IsOpen = 0,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Targets,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Holidays = @(),

        [Parameter(Mandatory)]
        [pscustomobject]$Settings,

        [Parameter()]
        [datetime]$AsOfUtc = [datetime]::UtcNow
    )

    $row = @($Targets | Where-Object {
            [string]$_.TicketType -eq $TicketType -and [int]$_.Priority -eq $Priority
        } | Select-Object -First 1)

    if ($null -eq $row -or $row.Count -eq 0) {
        throw "No target row for TicketType=$TicketType Priority=$Priority in targets.csv"
    }

    $target = $row[0]
    $responseTarget = [int]$target.ResponseTargetMin
    $resolveTarget = [int]$target.ResolveTargetMin
    $responseClock = [string]$target.ResponseClock
    $resolveClock = [string]$target.ResolveClock
    if ([string]::IsNullOrWhiteSpace($responseClock)) { $responseClock = 'Business' }
    if ([string]::IsNullOrWhiteSpace($resolveClock)) { $resolveClock = 'Business' }

    $responseMin = $null
    if ($null -ne $OpenedAtUtc -and $null -ne $FirstResponseAtUtc) {
        if ($responseClock -match '^(?i)calendar$') {
            $responseMin = Get-CalendarMinutes -StartUtc $OpenedAtUtc -EndUtc $FirstResponseAtUtc
        }
        else {
            $responseMin = Get-BusinessMinutes -StartUtc $OpenedAtUtc -EndUtc $FirstResponseAtUtc `
                -Holidays $Holidays -Settings $Settings
        }
    }

    $resolveEnd = $null
    if ($IsResolved -eq 1 -and $null -ne $EndAtUtc) {
        $resolveEnd = [datetime]$EndAtUtc
    }
    elseif ($IsOpen -eq 1) {
        $resolveEnd = $AsOfUtc
    }

    $resolveMin = $null
    if ($null -ne $OpenedAtUtc -and $null -ne $resolveEnd) {
        if ($resolveClock -match '^(?i)calendar$') {
            $resolveMin = Get-CalendarMinutes -StartUtc $OpenedAtUtc -EndUtc $resolveEnd
        }
        else {
            $resolveMin = Get-BusinessMinutes -StartUtc $OpenedAtUtc -EndUtc $resolveEnd `
                -Holidays $Holidays -Settings $Settings
        }
    }

    $metResponse = $null
    if ($null -ne $responseMin) {
        $metResponse = if ($responseMin -le $responseTarget) { 1 } else { 0 }
    }

    $metResolve = $null
    $resolveVsTargetPct = $null
    if ($null -ne $resolveMin -and $resolveTarget -gt 0) {
        $resolveVsTargetPct = [Math]::Round(
            (100.0 * [double]$resolveMin / [double]$resolveTarget),
            1,
            [System.MidpointRounding]::AwayFromZero
        )

        if ($IsResolved -eq 1) {
            $metResolve = if ($resolveMin -le $resolveTarget) { 1 } else { 0 }
        }
        elseif ($IsOpen -eq 1) {
            if ($resolveMin -le $resolveTarget) {
                $metResolve = $null  # not yet known
            }
            else {
                $metResolve = 0
            }
        }
    }

    # For resolved tickets, ResolveMin must reflect end-to-end duration (not as-of).
    $factResolveMin = $null
    if ($IsResolved -eq 1) {
        $factResolveMin = $resolveMin
    }
    elseif ($IsOpen -eq 1) {
        # Open tickets still get ResolveMin as minutes used so far for ops views.
        $factResolveMin = $resolveMin
    }

    return [pscustomobject]@{
        ResponseTargetMin   = $responseTarget
        ResolveTargetMin    = $resolveTarget
        ResponseClock       = $responseClock
        ResolveClock        = $resolveClock
        ClockType           = $resolveClock
        ResponseMin         = $responseMin
        ResolveMin          = $factResolveMin
        MetResponse         = $metResponse
        MetResolve          = $metResolve
        ResolveVsTargetPct  = $resolveVsTargetPct
    }
}
