#Requires -Version 7.4
function Get-RequestResolver {
    <#
    .SYNOPSIS
        Resolves the agent key for a Requested Item (resolved_by role).

    .DESCRIPTION
        Prefer closed_by when that sys_id is on the roster; otherwise use closed_by of
        the last closed Catalog Task (sc_task) for the request item. Catalog Tasks are
        treated as closed when state is 3 (Closed Complete) or closed_at is populated.

    .PARAMETER ClosedByKey
        sc_req_item.closed_by sys_id.

    .PARAMETER RequestItemSysId
        Parent RITM sys_id.

    .PARAMETER Tasks
        sc_task rows (may include other request items).

    .PARAMETER RosterSysIds
        Set or collection of roster agent sys_ids.

    .PARAMETER PersonToSysId
        Optional display-name / user_name → sys_id map for list.do CSV person fields.

    .EXAMPLE
        Get-RequestResolver -ClosedByKey $closedBy -RequestItemSysId $ritmId -Tasks $tasks -RosterSysIds $rosterIds
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$ClosedByKey,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$RequestItemSysId,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Tasks = @(),

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [string[]]$RosterSysIds = @(),

        [Parameter()]
        [AllowNull()]
        [hashtable]$PersonToSysId
    )

    $roster = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )
    foreach ($id in @($RosterSysIds)) {
        if (-not [string]::IsNullOrWhiteSpace($id)) {
            [void]$roster.Add($id.Trim())
        }
    }

    $closedByResolved = Resolve-SnPersonKey -Value $ClosedByKey -PersonToSysId $PersonToSysId
    if (-not [string]::IsNullOrWhiteSpace($closedByResolved) -and $roster.Contains($closedByResolved.Trim())) {
        return $closedByResolved.Trim()
    }

    $candidates = @()
    foreach ($task in @($Tasks)) {
        $parent = Get-SnRowProperty -Row $task -Name 'request_item'
        if ([string]::IsNullOrWhiteSpace($parent) -or $parent -ne $RequestItemSysId) {
            continue
        }

        $state = Get-SnRowProperty -Row $task -Name 'state'
        $closedAtText = Get-SnRowProperty -Row $task -Name 'closed_at'
        $closedAt = ConvertFrom-SnDateTime -Value $closedAtText
        $isClosed = ($state -eq '3') -or ($null -ne $closedAt)
        if (-not $isClosed) {
            continue
        }

        $taskClosedBy = Resolve-SnPersonKey -Value (Get-SnRowProperty -Row $task -Name 'closed_by') `
            -PersonToSysId $PersonToSysId
        if ([string]::IsNullOrWhiteSpace($taskClosedBy)) {
            continue
        }

        $sortAt = if ($null -ne $closedAt) { $closedAt } else { [datetime]::MinValue }
        $candidates += [pscustomobject]@{
            ClosedBy = $taskClosedBy.Trim()
            ClosedAt = $sortAt
        }
    }

    if ($candidates.Count -eq 0) {
        if (-not [string]::IsNullOrWhiteSpace($closedByResolved)) {
            return $closedByResolved.Trim()
        }
        return $null
    }

    $last = $candidates | Sort-Object ClosedAt | Select-Object -Last 1
    return [string]$last.ClosedBy
}
