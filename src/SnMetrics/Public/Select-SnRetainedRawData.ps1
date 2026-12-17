#Requires -Version 7.4
function Select-SnRetainedRawData {
    <#
    .SYNOPSIS
        Applies HistoryMonths retention to merged raw ticket and child rows.

    .DESCRIPTION
        Drops inactive tickets whose opened_at is older than HistoryMonths before
        AsOfUtc, then drops child sc_task / journal / state-change rows whose parent
        ticket sys_id is no longer retained. Active tickets are kept regardless of age.

    .PARAMETER Incidents
        Merged incident rows.

    .PARAMETER ReqItems
        Merged sc_req_item rows.

    .PARAMETER Tasks
        Merged sc_task rows.

    .PARAMETER Journals
        Merged journal comment rows.

    .PARAMETER StateChanges
        Merged sys_audit or metric_instance rows.

    .PARAMETER HistoryMonths
        Retention window from settings.

    .PARAMETER AsOfUtc
        Reference time for the cutoff (default: current UTC).

    .EXAMPLE
        Select-SnRetainedRawData -Incidents $i -ReqItems $r -Tasks $t -Journals $j `
            -StateChanges $s -HistoryMonths 12
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$Incidents = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$ReqItems = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$Tasks = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$Journals = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$StateChanges = @(),

        [Parameter(Mandatory)]
        [ValidateRange(1, 120)]
        [int]$HistoryMonths,

        [Parameter()]
        [datetime]$AsOfUtc = [datetime]::UtcNow
    )

    $cutoff = $AsOfUtc.ToUniversalTime().AddMonths(-1 * $HistoryMonths)

    # Normalize: PowerShell treats a lone $null as @($null) (one element) under foreach.
    $Incidents = @($Incidents | Where-Object { $null -ne $_ })
    $ReqItems = @($ReqItems | Where-Object { $null -ne $_ })
    $Tasks = @($Tasks | Where-Object { $null -ne $_ })
    $Journals = @($Journals | Where-Object { $null -ne $_ })
    $StateChanges = @($StateChanges | Where-Object { $null -ne $_ })

    $testKeep = {
        param($row)
        $opened = $null
        if ($null -ne $row.PSObject.Properties['opened_at']) {
            $opened = ConvertFrom-SnDateTime -Value ([string]$row.opened_at)
        }
        if ($null -eq $opened) {
            return $true
        }
        if ($opened -ge $cutoff) {
            return $true
        }
        return (Test-SnRowActive -Row $row)
    }

    $keptIncidents = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $Incidents) {
        if (& $testKeep $row) {
            $keptIncidents.Add($row)
        }
    }

    $keptReqItems = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $ReqItems) {
        if (& $testKeep $row) {
            $keptReqItems.Add($row)
        }
    }

    $keptTicketIds = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )
    $keptRitmIds = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )

    foreach ($row in $keptIncidents) {
        [void]$keptTicketIds.Add([string]$row.sys_id)
    }
    foreach ($row in $keptReqItems) {
        $id = [string]$row.sys_id
        [void]$keptTicketIds.Add($id)
        [void]$keptRitmIds.Add($id)
    }

    $keptTasks = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $Tasks) {
        $parent = $null
        if ($null -ne $row.PSObject.Properties['request_item']) {
            $parent = [string]$row.request_item
        }
        if ($parent -and $keptRitmIds.Contains($parent)) {
            $keptTasks.Add($row)
        }
    }

    $keptJournals = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $Journals) {
        $parent = $null
        if ($null -ne $row.PSObject.Properties['element_id']) {
            $parent = [string]$row.element_id
        }
        if ($parent -and $keptTicketIds.Contains($parent)) {
            $keptJournals.Add($row)
        }
    }

    $keptState = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $StateChanges) {
        $parent = $null
        if ($null -ne $row.PSObject.Properties['documentkey'] -and
            -not [string]::IsNullOrWhiteSpace([string]$row.documentkey)) {
            $parent = [string]$row.documentkey
        }
        elseif ($null -ne $row.PSObject.Properties['id'] -and
            -not [string]::IsNullOrWhiteSpace([string]$row.id)) {
            $parent = [string]$row.id
        }
        if ($parent -and $keptTicketIds.Contains($parent)) {
            $keptState.Add($row)
        }
    }

    [pscustomobject]@{
        Incidents    = $keptIncidents.ToArray()
        ReqItems     = $keptReqItems.ToArray()
        Tasks        = $keptTasks.ToArray()
        Journals     = $keptJournals.ToArray()
        StateChanges = $keptState.ToArray()
        CutoffUtc    = $cutoff
        DroppedIncidentCount = ($Incidents.Count - $keptIncidents.Count)
        DroppedReqItemCount  = ($ReqItems.Count - $keptReqItems.Count)
    }
}
