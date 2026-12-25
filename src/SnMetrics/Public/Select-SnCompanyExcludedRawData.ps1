#Requires -Version 7.4
function Select-SnCompanyExcludedRawData {
    <#
    .SYNOPSIS
        Drops tickets whose company matches an exclusion rule and their child raw rows.

    .DESCRIPTION
        Empty company is kept. A ticket is dropped when company.name starts with
        CompanyExcludePrefix or contains a CompanyExcludeContains phrase. Used after
        browser list.do extract, which omits company.name NOT LIKE filters so tickets
        with no company are downloaded. Child sc_task, journal, and state-change rows
        for dropped parents are removed.

    .PARAMETER Incidents
        Incident rows.

    .PARAMETER ReqItems
        sc_req_item rows.

    .PARAMETER Tasks
        sc_task rows.

    .PARAMETER Journals
        Journal comment rows.

    .PARAMETER StateChanges
        sys_audit or metric_instance rows.

    .PARAMETER Settings
        Settings with CompanyExcludePrefix and optional CompanyExcludeContains.

    .EXAMPLE
        Select-SnCompanyExcludedRawData -Incidents $i -ReqItems $r -Tasks $t `
            -Journals $j -StateChanges $s -Settings $settings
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
        [pscustomobject]$Settings
    )

    $Incidents = @($Incidents | Where-Object { $null -ne $_ })
    $ReqItems = @($ReqItems | Where-Object { $null -ne $_ })
    $Tasks = @($Tasks | Where-Object { $null -ne $_ })
    $Journals = @($Journals | Where-Object { $null -ne $_ })
    $StateChanges = @($StateChanges | Where-Object { $null -ne $_ })

    $keptIncidents = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $Incidents) {
        $companyName = Get-SnRowProperty -Row $row -Name 'company.name'
        if ([string]::IsNullOrWhiteSpace($companyName)) {
            $companyName = Get-SnRowProperty -Row $row -Name 'company'
        }
        if (-not (Test-SnCompanyExcluded -CompanyName $companyName -Settings $Settings)) {
            $keptIncidents.Add($row)
        }
    }

    $keptReqItems = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $ReqItems) {
        $companyName = Get-SnRowProperty -Row $row -Name 'company.name'
        if ([string]::IsNullOrWhiteSpace($companyName)) {
            $companyName = Get-SnRowProperty -Row $row -Name 'company'
        }
        if (-not (Test-SnCompanyExcluded -CompanyName $companyName -Settings $Settings)) {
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
        $parent = Get-SnRowProperty -Row $row -Name 'request_item'
        if ($parent -and $keptRitmIds.Contains($parent)) {
            $keptTasks.Add($row)
        }
    }

    $keptJournals = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $Journals) {
        $parent = Get-SnRowProperty -Row $row -Name 'element_id'
        if ($parent -and $keptTicketIds.Contains($parent)) {
            $keptJournals.Add($row)
        }
    }

    $keptState = [System.Collections.Generic.List[object]]::new()
    foreach ($row in $StateChanges) {
        $parent = Get-SnRowProperty -Row $row -Name 'documentkey'
        if ([string]::IsNullOrWhiteSpace($parent)) {
            $parent = Get-SnRowProperty -Row $row -Name 'id'
        }
        if ($parent -and $keptTicketIds.Contains($parent)) {
            $keptState.Add($row)
        }
    }

    return [pscustomobject]@{
        Incidents            = $keptIncidents.ToArray()
        ReqItems             = $keptReqItems.ToArray()
        Tasks                = $keptTasks.ToArray()
        Journals             = $keptJournals.ToArray()
        StateChanges         = $keptState.ToArray()
        DroppedIncidentCount = ($Incidents.Count - $keptIncidents.Count)
        DroppedReqItemCount  = ($ReqItems.Count - $keptReqItems.Count)
    }
}
