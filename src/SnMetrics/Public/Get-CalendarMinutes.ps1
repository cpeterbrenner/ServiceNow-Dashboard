#Requires -Version 7.4
function Get-CalendarMinutes {
    <#
    .SYNOPSIS
        Returns elapsed calendar minutes between two UTC timestamps.

    .DESCRIPTION
        Returns $null when either timestamp is missing. Returns 0 when EndUtc is
        earlier than StartUtc. Used when a target row's clock type is Calendar.

    .PARAMETER StartUtc
        Interval start (UTC).

    .PARAMETER EndUtc
        Interval end (UTC).

    .EXAMPLE
        Get-CalendarMinutes -StartUtc $opened -EndUtc $resolved
    #>
    [CmdletBinding()]
    [OutputType([Nullable[double]])]
    param(
        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$StartUtc,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$EndUtc
    )

    if ($null -eq $StartUtc -or $null -eq $EndUtc) {
        return $null
    }

    $start = [datetime]$StartUtc
    $end = [datetime]$EndUtc
    if ($end -lt $start) {
        return [double]0
    }

    return [Math]::Round(($end - $start).TotalMinutes, 0, [System.MidpointRounding]::AwayFromZero)
}
