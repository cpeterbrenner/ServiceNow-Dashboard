#Requires -Version 7.4
function Get-TicketStatusFlags {
    <#
    .SYNOPSIS
        Computes IsOpen, IsResolved, IsCancelled, IsOnHold, and BusinessDaysSinceUpdate.

    .DESCRIPTION
        Incident: Resolved/Closed = state 6 or 7 with resolved_at; Cancelled = 8; On Hold = 3.
        Request: Resolved = state 3 (Closed Complete); Cancelled = 4 or 7; On Hold = -5.
        BusinessDaysSinceUpdate is the DimDate BusinessDayIndex delta from LastUpdateUtc
        (or OpenedUtc) to AsOfUtc.

    .PARAMETER TicketType
        Incident or Request.

    .PARAMETER State
        ServiceNow state value.

    .PARAMETER ResolvedAtUtc
        Incident resolved_at (UTC). Required for IsResolved on incidents.

    .PARAMETER LastUpdateUtc
        sys_updated_on (UTC).

    .PARAMETER OpenedUtc
        opened_at (UTC), used when LastUpdateUtc is missing.

    .PARAMETER AsOfUtc
        Reference time for BusinessDaysSinceUpdate (usually transform run time).

    .PARAMETER DateIndex
        Hashtable of yyyy-MM-dd (Eastern date) → BusinessDayIndex.

    .PARAMETER Settings
        Settings with TimeZoneId for Eastern date keys.

    .EXAMPLE
        Get-TicketStatusFlags -TicketType Incident -State 6 -ResolvedAtUtc $resolved -LastUpdateUtc $updated -AsOfUtc $now -DateIndex $idx -Settings $settings
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Incident', 'Request')]
        [string]$TicketType,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$State,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$ResolvedAtUtc,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$LastUpdateUtc,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$OpenedUtc,

        [Parameter()]
        [datetime]$AsOfUtc = [datetime]::UtcNow,

        [Parameter()]
        [AllowNull()]
        [hashtable]$DateIndex,

        [Parameter(Mandatory)]
        [pscustomobject]$Settings
    )

    $stateText = if ($null -eq $State) { '' } else { $State.Trim() }
    $isResolved = $false
    $isCancelled = $false
    $isOnHold = $false

    if ($TicketType -eq 'Incident') {
        if (($stateText -eq '6' -or $stateText -eq '7') -and $null -ne $ResolvedAtUtc) {
            $isResolved = $true
        }
        if ($stateText -eq '8') {
            $isCancelled = $true
        }
        if ($stateText -eq '3') {
            $isOnHold = $true
        }
    }
    else {
        if ($stateText -eq '3') {
            $isResolved = $true
        }
        if ($stateText -eq '4' -or $stateText -eq '7') {
            $isCancelled = $true
        }
        if ($stateText -eq '-5') {
            $isOnHold = $true
        }
    }

    $isOpen = -not $isResolved -and -not $isCancelled

    $businessDaysSinceUpdate = $null
    $anchor = if ($null -ne $LastUpdateUtc) { [datetime]$LastUpdateUtc } else { $OpenedUtc }
    if ($null -ne $anchor -and $null -ne $DateIndex) {
        $tzId = [string]$Settings.TimeZoneId
        $anchorEt = ConvertTo-SnEasternDateTime -UtcDateTime ([datetime]$anchor) -TimeZoneId $tzId
        $asOfEt = ConvertTo-SnEasternDateTime -UtcDateTime $AsOfUtc -TimeZoneId $tzId
        $anchorKey = $anchorEt.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
        $asOfKey = $asOfEt.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
        if ($DateIndex.ContainsKey($anchorKey) -and $DateIndex.ContainsKey($asOfKey)) {
            $businessDaysSinceUpdate = [int]$DateIndex[$asOfKey] - [int]$DateIndex[$anchorKey]
            if ($businessDaysSinceUpdate -lt 0) {
                $businessDaysSinceUpdate = 0
            }
        }
    }

    return [pscustomobject]@{
        IsOpen                 = [int][bool]$isOpen
        IsResolved             = [int][bool]$isResolved
        IsCancelled            = [int][bool]$isCancelled
        IsOnHold               = [int][bool]$isOnHold
        BusinessDaysSinceUpdate = $businessDaysSinceUpdate
    }
}
