#Requires -Version 7.4
function Get-FcrFlags {
    <#
    .SYNOPSIS
        Computes FCREligible and IsFCR for an incident.

    .DESCRIPTION
        FCREligible = Incident and live channel and resolved.
        IsFCR = eligible, no reassignment, no reopen, ResolvedByKey equals OpenedByKey,
        and business minutes from opened to resolved are within FcrWindowBusinessMinutes.

    .PARAMETER TicketType
        Incident or Request.

    .PARAMETER IsLiveChannel
        1 when contact_type is a live channel per channels.csv.

    .PARAMETER IsResolved
        1 when the ticket is resolved.

    .PARAMETER ReassignmentCount
        reassignment_count.

    .PARAMETER ReopenCount
        reopen_count (incidents).

    .PARAMETER OpenedByKey
        opened_by sys_id.

    .PARAMETER ResolvedByKey
        resolved_by sys_id.

    .PARAMETER OpenedAtUtc
        opened_at (UTC).

    .PARAMETER ResolvedAtUtc
        resolved_at (UTC).

    .PARAMETER Holidays
        Holiday list for the FCR window.

    .PARAMETER Settings
        Settings including FcrWindowBusinessMinutes.

    .EXAMPLE
        Get-FcrFlags -TicketType Incident -IsLiveChannel 1 -IsResolved 1 ...
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Incident', 'Request')]
        [string]$TicketType,

        [Parameter()]
        [int]$IsLiveChannel = 0,

        [Parameter()]
        [int]$IsResolved = 0,

        [Parameter()]
        [AllowNull()]
        [Nullable[int]]$ReassignmentCount = 0,

        [Parameter()]
        [AllowNull()]
        [Nullable[int]]$ReopenCount = 0,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$OpenedByKey,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$ResolvedByKey,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$OpenedAtUtc,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$ResolvedAtUtc,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Holidays = @(),

        [Parameter(Mandatory)]
        [pscustomobject]$Settings
    )

    $eligible = ($TicketType -eq 'Incident') -and ($IsLiveChannel -eq 1) -and ($IsResolved -eq 1)
    $isFcr = $false

    if ($eligible) {
        $reassign = if ($null -eq $ReassignmentCount) { 0 } else { [int]$ReassignmentCount }
        $reopen = if ($null -eq $ReopenCount) { 0 } else { [int]$ReopenCount }
        $sameAgent = -not [string]::IsNullOrWhiteSpace($OpenedByKey) -and
            -not [string]::IsNullOrWhiteSpace($ResolvedByKey) -and
            $OpenedByKey.Trim().Equals($ResolvedByKey.Trim(), [System.StringComparison]::OrdinalIgnoreCase)

        $window = [int]$Settings.FcrWindowBusinessMinutes
        $minutes = Get-BusinessMinutes -StartUtc $OpenedAtUtc -EndUtc $ResolvedAtUtc `
            -Holidays $Holidays -Settings $Settings

        if ($reassign -eq 0 -and $reopen -eq 0 -and $sameAgent -and $null -ne $minutes -and $minutes -le $window) {
            $isFcr = $true
        }
    }

    return [pscustomobject]@{
        FCREligible = [int][bool]$eligible
        IsFCR       = [int][bool]$isFcr
    }
}
