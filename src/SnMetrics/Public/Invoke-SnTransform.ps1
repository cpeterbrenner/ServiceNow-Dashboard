#Requires -Version 7.4
function Invoke-SnTransform {
    <#
    .SYNOPSIS
        Transforms raw ServiceNow CSVs into curated fact and dimension tables.

    .DESCRIPTION
        Loads config and data/raw, applies defensive company/service_offering/opened_by scope drops,
        computes status flags, first response, targets, FCR, request resolvers, VIP
        caller flags, AssignedToName, and TicketUrl, then writes FactTicket, DimDate, DimAgent, DimAgentDay, DimTarget, and
        ConfigScore to data/curated (UTF-8 no BOM). Also writes docs/validation-sample.csv
        (up to 25 resolved tickets). Logs FirstResponseSource distribution.

    .PARAMETER ConfigRoot
        Optional config folder.

    .PARAMETER DataRoot
        Optional data root override.

    .PARAMETER DocsPath
        Optional path for validation-sample.csv (default: <repo>/docs).

    .PARAMETER AsOfUtc
        Optional run-time anchor (tests).

    .EXAMPLE
        Invoke-SnTransform
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [string]$ConfigRoot,

        [Parameter()]
        [string]$DataRoot,

        [Parameter()]
        [string]$DocsPath,

        [Parameter()]
        [datetime]$AsOfUtc = [datetime]::UtcNow
    )

    $startedAt = [datetime]::UtcNow
    $runId = [guid]::NewGuid().ToString('N')

    $configParams = @{}
    if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
        $configParams['ConfigRoot'] = $ConfigRoot
    }
    $config = Get-SnConfig @configParams
    $Settings = $config.Settings
    if ([string]::IsNullOrWhiteSpace($ConfigRoot)) {
        $ConfigRoot = $config.ConfigRoot
    }

    $dataRootResolved = Resolve-SnDataRoot -Settings $Settings -DataRoot $DataRoot
    $rawDir = Join-Path $dataRootResolved 'raw'
    $curatedDir = Join-Path $dataRootResolved 'curated'
    if (-not (Test-Path -LiteralPath $curatedDir)) {
        New-Item -ItemType Directory -Path $curatedDir -Force | Out-Null
    }

    if ([string]::IsNullOrWhiteSpace($DocsPath)) {
        $DocsPath = Join-Path $script:SnMetricsRepoRoot 'docs'
    }
    if (-not (Test-Path -LiteralPath $DocsPath)) {
        New-Item -ItemType Directory -Path $DocsPath -Force | Out-Null
    }

    Write-SnLog -Level INFO -Message "Invoke-SnTransform starting runId=$runId"

    $incidentsRaw = @(Import-SnCsv -Path (Join-Path $rawDir 'incident.csv'))
    $reqItemsRaw = @(Import-SnCsv -Path (Join-Path $rawDir 'sc_req_item.csv'))
    $tasks = @(Import-SnCsv -Path (Join-Path $rawDir 'sc_task.csv'))
    $journals = @(Import-SnCsv -Path (Join-Path $rawDir 'journal_comments.csv'))
    $stateChanges = @(Import-SnCsv -Path (Join-Path $rawDir 'state_changes.csv'))
    $sysUsers = @(Import-SnCsv -Path (Join-Path $rawDir 'sys_user.csv'))

    $incScope = Select-SnInScopeTickets -Tickets $incidentsRaw -Settings $Settings
    $reqScope = Select-SnInScopeTickets -Tickets $reqItemsRaw -Settings $Settings
    Write-SnLog -Level INFO -Message ("Scope drops incidents BSI={0} offering={1} openedBy={2}; ritm BSI={3} offering={4} openedBy={5}" -f `
            $incScope.DroppedBsiCount, $incScope.DroppedOfferingCount, $incScope.DroppedOpenedByCount,
        $reqScope.DroppedBsiCount, $reqScope.DroppedOfferingCount, $reqScope.DroppedOpenedByCount)

    $dimDate = @(New-SnDimDate -Holidays $config.Holidays -Settings $Settings -AsOfUtc $AsOfUtc)
    $dateIndex = @{}
    foreach ($d in $dimDate) {
        $dateIndex[[string]$d.Date] = [int]$d.BusinessDayIndex
    }

    $dimAgent = @(New-SnDimAgent -Roster $config.Roster -SysUsers $sysUsers -Settings $Settings `
            -AsOfDate (ConvertTo-SnEasternDateTime -UtcDateTime $AsOfUtc -TimeZoneId ([string]$Settings.TimeZoneId)).Date)
    $dimAgentDay = @(New-SnDimAgentDay -Roster $config.Roster -DimDate $dimDate -Absences $config.Absences)

    $dimTarget = @(
        foreach ($t in @($config.Targets)) {
            [pscustomobject]@{
                TicketType        = [string]$t.TicketType
                Priority          = [int]$t.Priority
                ResponseTargetMin = [int]$t.ResponseTargetMin
                ResolveTargetMin  = [int]$t.ResolveTargetMin
                ClockType         = if ([string]::IsNullOrWhiteSpace([string]$t.ResolveClock)) { 'Business' } else { [string]$t.ResolveClock }
            }
        }
    )

    $configScore = @(
        foreach ($s in @($config.ScoreConfig)) {
            [pscustomobject]@{
                Component      = [string]$s.Component
                Weight         = [decimal]$s.Weight
                Direction      = [string]$s.Direction
                FloorOrCeiling = [string]$s.FloorOrCeiling
                Target         = [string]$s.Target
                MinSample      = [int]$s.MinSample
            }
        }
    )

    $liveChannels = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )
    foreach ($ch in @($config.Channels)) {
        $isLive = [string]$ch.IsLive
        if ($isLive -eq 'true' -or $isLive -eq '1' -or $isLive -eq 'True') {
            [void]$liveChannels.Add([string]$ch.ContactType)
        }
    }

    $rosterIds = @($config.Roster | ForEach-Object { [string]$_.UserSysId } | Where-Object { $_ })
    # list.do CSV puts display names in opened_by / assigned_to / resolved_by; map to sys_id for TREATAS.
    $personToSysId = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
    $userNameToSysId = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($agent in @($config.Roster)) {
        $sysId = [string]$agent.UserSysId
        if ([string]::IsNullOrWhiteSpace($sysId)) { continue }
        $agentName = [string]$agent.AgentName
        $userName = [string]$agent.UserName
        if (-not [string]::IsNullOrWhiteSpace($agentName)) {
            $personToSysId[$agentName] = $sysId
        }
        if (-not [string]::IsNullOrWhiteSpace($userName)) {
            $personToSysId[$userName] = $sysId
            $userNameToSysId[$userName] = $sysId
        }
    }
    foreach ($u in @($sysUsers)) {
        $un = Get-SnRowProperty -Row $u -Name 'user_name'
        $id = Get-SnRowProperty -Row $u -Name 'sys_id'
        $displayName = Get-SnRowProperty -Row $u -Name 'name'
        if (-not [string]::IsNullOrWhiteSpace($id)) {
            if (-not [string]::IsNullOrWhiteSpace($un)) {
                $personToSysId[$un] = $id
                $userNameToSysId[$un] = $id
            }
            if (-not [string]::IsNullOrWhiteSpace($displayName)) {
                $personToSysId[$displayName] = $id
            }
        }
    }
    $sysIdToName = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($agent in @($config.Roster)) {
        $sysId = [string]$agent.UserSysId
        $agentName = [string]$agent.AgentName
        if (-not [string]::IsNullOrWhiteSpace($sysId) -and -not [string]::IsNullOrWhiteSpace($agentName)) {
            $sysIdToName[$sysId] = $agentName
        }
    }
    foreach ($u in @($sysUsers)) {
        $id = Get-SnRowProperty -Row $u -Name 'sys_id'
        $displayName = Get-SnRowProperty -Row $u -Name 'name'
        if (-not [string]::IsNullOrWhiteSpace($id) -and -not [string]::IsNullOrWhiteSpace($displayName) -and
            -not $sysIdToName.ContainsKey($id)) {
            $sysIdToName[$id] = $displayName
        }
    }

    $sourceOrder = @($Settings.FirstResponseSourceOrder | ForEach-Object { [string]$_ })
    $tzId = [string]$Settings.TimeZoneId
    $factRows = [System.Collections.Generic.List[object]]::new()
    $frSourceCounts = @{}

    $processTicket = {
        param(
            [object]$Row,
            [string]$TicketType
        )

        $ticketKey = Get-SnRowProperty -Row $Row -Name 'sys_id'
        if ([string]::IsNullOrWhiteSpace($ticketKey)) { return }

        $priorityText = Get-SnRowProperty -Row $Row -Name 'priority'
        $priority = ConvertTo-SnPriority -Value $priorityText
        if ($null -eq $priority) {
            Write-SnLog -Level WARN -Message "Skipping ticket $ticketKey with invalid priority '$priorityText'"
            return
        }

        $openedAt = ConvertFrom-SnDateTime -Value (Get-SnRowProperty -Row $Row -Name 'opened_at')
        $updatedAt = ConvertFrom-SnDateTime -Value (Get-SnRowProperty -Row $Row -Name 'sys_updated_on')
        $state = Get-SnRowProperty -Row $Row -Name 'state'

        $endAt = $null
        $resolvedByKey = $null
        $callerUserName = $null
        $callerKey = $null
        $category = $null
        $subcategory = $null
        $catalogItem = $null
        $reopenCount = 0

        if ($TicketType -eq 'Incident') {
            $endAt = ConvertFrom-SnDateTime -Value (Get-SnRowProperty -Row $Row -Name 'resolved_at')
            $resolvedByKey = Resolve-SnPersonKey -Value (Get-SnRowProperty -Row $Row -Name 'resolved_by') `
                -PersonToSysId $personToSysId
            $callerUserName = Get-SnRowProperty -Row $Row -Name 'caller_id.user_name'
            $callerKey = Resolve-SnPersonKey -Value (Get-SnRowProperty -Row $Row -Name 'caller_id') `
                -PersonToSysId $personToSysId
            $category = Get-SnRowProperty -Row $Row -Name 'category'
            $subcategory = Get-SnRowProperty -Row $Row -Name 'subcategory'
            $reopenText = Get-SnRowProperty -Row $Row -Name 'reopen_count'
            if (-not [string]::IsNullOrWhiteSpace($reopenText)) {
                [void][int]::TryParse($reopenText, [ref]$reopenCount)
            }
        }
        else {
            $endAt = ConvertFrom-SnDateTime -Value (Get-SnRowProperty -Row $Row -Name 'closed_at')
            $closedBy = Resolve-SnPersonKey -Value (Get-SnRowProperty -Row $Row -Name 'closed_by') `
                -PersonToSysId $personToSysId
            $resolvedByKey = Get-RequestResolver -ClosedByKey $closedBy -RequestItemSysId $ticketKey `
                -Tasks $tasks -RosterSysIds $rosterIds -PersonToSysId $personToSysId
            $callerUserName = Get-SnRowProperty -Row $Row -Name 'requested_for.user_name'
            $callerKey = Resolve-SnPersonKey -Value (Get-SnRowProperty -Row $Row -Name 'requested_for') `
                -PersonToSysId $personToSysId
            $catalogItem = Get-SnRowProperty -Row $Row -Name 'cat_item.name'
        }

        $status = Get-TicketStatusFlags -TicketType $TicketType -State $state `
            -ResolvedAtUtc $(if ($TicketType -eq 'Incident') { $endAt } else { $null }) `
            -LastUpdateUtc $updatedAt -OpenedUtc $openedAt -AsOfUtc $AsOfUtc `
            -DateIndex $dateIndex -Settings $Settings

        # Requests: IsResolved already set from state 3; ensure EndAt present.
        if ($TicketType -eq 'Request' -and $status.IsResolved -eq 1 -and $null -eq $endAt) {
            # Closed Complete without closed_at — treat as not resolved for time metrics.
            $status = [pscustomobject]@{
                IsOpen                  = 1
                IsResolved              = 0
                IsCancelled             = $status.IsCancelled
                IsOnHold                = $status.IsOnHold
                BusinessDaysSinceUpdate = $status.BusinessDaysSinceUpdate
            }
        }

        $first = Get-FirstResponse -TicketSysId $ticketKey -TicketType $TicketType `
            -CallerUserName $callerUserName -OpenedAtUtc $openedAt -ResolutionAtUtc $endAt `
            -ResolutionByKey $resolvedByKey -JournalComments $journals -StateChanges $stateChanges `
            -SourceOrder $sourceOrder -UserNameToSysId $userNameToSysId -Settings $Settings

        if (-not [string]::IsNullOrWhiteSpace($first.FirstResponseSource)) {
            $src = [string]$first.FirstResponseSource
            if (-not $frSourceCounts.ContainsKey($src)) { $frSourceCounts[$src] = 0 }
            $frSourceCounts[$src]++
        }

        $target = Get-TargetResult -TicketType $TicketType -Priority $priority `
            -OpenedAtUtc $openedAt -FirstResponseAtUtc $first.FirstResponseAtUtc `
            -EndAtUtc $endAt -IsResolved $status.IsResolved -IsOpen $status.IsOpen `
            -Targets $config.Targets -Holidays $config.Holidays -Settings $Settings `
            -AsOfUtc $AsOfUtc

        $contactType = Get-SnRowProperty -Row $Row -Name 'contact_type'
        $isLive = if (-not [string]::IsNullOrWhiteSpace($contactType) -and $liveChannels.Contains($contactType)) { 1 } else { 0 }

        $openedByKey = Resolve-SnPersonKey -Value (Get-SnRowProperty -Row $Row -Name 'opened_by') `
            -PersonToSysId $personToSysId
        $assignedToKey = Resolve-SnPersonKey -Value (Get-SnRowProperty -Row $Row -Name 'assigned_to') `
            -PersonToSysId $personToSysId
        $assignedToName = Get-SnAssigneeDisplayName -Row $Row -SysIdToName $sysIdToName
        $reassignCount = 0
        $reassignText = Get-SnRowProperty -Row $Row -Name 'reassignment_count'
        if (-not [string]::IsNullOrWhiteSpace($reassignText)) {
            [void][int]::TryParse($reassignText, [ref]$reassignCount)
        }

        $fcr = Get-FcrFlags -TicketType $TicketType -IsLiveChannel $isLive `
            -IsResolved $status.IsResolved -ReassignmentCount $reassignCount `
            -ReopenCount $reopenCount -OpenedByKey $openedByKey -ResolvedByKey $resolvedByKey `
            -OpenedAtUtc $openedAt -ResolvedAtUtc $endAt -Holidays $config.Holidays `
            -Settings $Settings

        $callerName = Get-SnCallerDisplayName -Row $Row -TicketType $TicketType
        $isVip = if (Test-SnVipName -CallerName $callerName -VipUsers $config.VipUsers) { 1 } else { 0 }

        $openedEt = $null
        $openedDate = $null
        $openedBdIndex = $null
        if ($null -ne $openedAt) {
            $openedEt = ConvertTo-SnEasternDateTime -UtcDateTime ([datetime]$openedAt) -TimeZoneId $tzId
            $openedDate = Format-SnIsoDate -Value $openedEt
            if ($dateIndex.ContainsKey($openedDate)) {
                $openedBdIndex = [int]$dateIndex[$openedDate]
            }
        }

        $endEt = $null
        $endDate = $null
        if ($null -ne $endAt -and $status.IsResolved -eq 1) {
            $endEt = ConvertTo-SnEasternDateTime -UtcDateTime ([datetime]$endAt) -TimeZoneId $tzId
            $endDate = Format-SnIsoDate -Value $endEt
        }

        $frEtText = $null
        if ($null -ne $first.FirstResponseAtET) {
            $frEtText = Format-SnIsoDateTime -Value $first.FirstResponseAtET
        }

        $factRows.Add([pscustomobject]@{
                TicketKey               = $ticketKey
                TicketNumber            = Get-SnRowProperty -Row $Row -Name 'number'
                TicketType              = $TicketType
                TicketUrl               = Get-SnTicketUrl -InstanceUrl ([string]$Settings.InstanceUrl) -TicketType $TicketType -TicketKey $ticketKey
                Priority                = $priority
                State                   = $state
                IsOpen                  = $status.IsOpen
                IsResolved              = $status.IsResolved
                IsCancelled             = $status.IsCancelled
                ContactType             = $contactType
                IsLiveChannel           = $isLive
                Category                = $category
                Subcategory             = $subcategory
                CatalogItem             = $catalogItem
                CompanyName             = Get-SnRowProperty -Row $Row -Name 'company.name'
                ShortDescription        = Get-SnRowProperty -Row $Row -Name 'short_description'
                OpenedAtET              = if ($null -eq $openedEt) { $null } else { Format-SnIsoDateTime -Value $openedEt }
                OpenedDate              = $openedDate
                EndAtET                 = if ($null -eq $endEt) { $null } else { Format-SnIsoDateTime -Value $endEt }
                EndDate                 = $endDate
                OpenedByKey             = $openedByKey
                AssignedToKey           = $assignedToKey
                AssignedToName          = $assignedToName
                ResolvedByKey           = $resolvedByKey
                FirstResponderKey       = $first.FirstResponderKey
                FirstResponseAtET       = $frEtText
                FirstResponseSource     = $first.FirstResponseSource
                ResponseMin             = $target.ResponseMin
                ResolveMin              = $target.ResolveMin
                ResponseTargetMin       = $target.ResponseTargetMin
                ResolveTargetMin        = $target.ResolveTargetMin
                ClockType               = $target.ClockType
                MetResponse             = $target.MetResponse
                MetResolve              = $target.MetResolve
                ResolveVsTargetPct      = $target.ResolveVsTargetPct
                ReassignmentCount       = $reassignCount
                ReopenCount             = $reopenCount
                IsReassigned            = [int]($reassignCount -gt 0)
                IsReopened              = [int]($reopenCount -gt 0)
                FCREligible             = $fcr.FCREligible
                IsFCR                   = $fcr.IsFCR
                IsOnHold                = $status.IsOnHold
                BusinessDaysSinceUpdate = $status.BusinessDaysSinceUpdate
                CallerKey               = $callerKey
                CallerName              = $callerName
                IsVip                   = $isVip
                OpenedBusinessDayIndex  = $openedBdIndex
            })
    }

    foreach ($row in @($incScope.Tickets)) {
        & $processTicket -Row $row -TicketType 'Incident'
    }
    foreach ($row in @($reqScope.Tickets)) {
        & $processTicket -Row $row -TicketType 'Request'
    }

    $distParts = @(
        $frSourceCounts.GetEnumerator() |
            Sort-Object Name |
            ForEach-Object { "$($_.Key)=$($_.Value)" }
    )
    $distText = if ($distParts.Count -eq 0) { '(none)' } else { $distParts -join '; ' }
    Write-SnLog -Level INFO -Message "FirstResponseSource distribution: $distText"

    $incidentWithFr = @($factRows | Where-Object { $_.TicketType -eq 'Incident' -and $_.FirstResponseSource })
    if ($incidentWithFr.Count -gt 0) {
        $resolutionFallback = @($incidentWithFr | Where-Object { $_.FirstResponseSource -eq 'resolution' }).Count
        $pct = [Math]::Round(100.0 * $resolutionFallback / $incidentWithFr.Count, 1)
        Write-SnLog -Level INFO -Message "Incident first-response resolution fallback: $resolutionFallback / $($incidentWithFr.Count) ($pct%)"
        if ($pct -ge 10) {
            Write-SnLog -Level WARN -Message "Resolution fallback on incidents is ${pct}% (threshold under 10%). Check journal/audit access."
        }
    }

    $validation = @(New-SnValidationSample -FactTickets $factRows)
    if ($validation.Count -lt 25) {
        Write-SnLog -Level WARN -Message "validation-sample.csv has $($validation.Count) rows (wanted 25 resolved with ≥3 per priority)."
    }

    $factTicketColumns = @(
        'TicketKey', 'TicketNumber', 'TicketType', 'TicketUrl', 'Priority', 'State',
        'IsOpen', 'IsResolved', 'IsCancelled', 'ContactType', 'IsLiveChannel',
        'Category', 'Subcategory', 'CatalogItem', 'CompanyName', 'ShortDescription',
        'OpenedAtET', 'OpenedDate', 'EndAtET', 'EndDate',
        'OpenedByKey', 'AssignedToKey', 'AssignedToName', 'ResolvedByKey', 'FirstResponderKey',
        'FirstResponseAtET', 'FirstResponseSource', 'ResponseMin', 'ResolveMin',
        'ResponseTargetMin', 'ResolveTargetMin', 'ClockType',
        'MetResponse', 'MetResolve', 'ResolveVsTargetPct',
        'ReassignmentCount', 'ReopenCount', 'IsReassigned', 'IsReopened',
        'FCREligible', 'IsFCR', 'IsOnHold', 'BusinessDaysSinceUpdate',
        'CallerKey', 'CallerName', 'IsVip', 'OpenedBusinessDayIndex'
    )

    Export-SnCsv -InputObject $factRows -Path (Join-Path $curatedDir 'FactTicket.csv') -ColumnNames $factTicketColumns
    Export-SnCsv -InputObject $dimDate -Path (Join-Path $curatedDir 'DimDate.csv') -ColumnNames @(
        'Date', 'Year', 'MonthStart', 'WeekStart', 'IsBusinessDay', 'IsHoliday', 'BusinessDayIndex'
    )
    Export-SnCsv -InputObject $dimAgent -Path (Join-Path $curatedDir 'DimAgent.csv') -ColumnNames @(
        'AgentKey', 'AgentName', 'UserName', 'StartDate', 'EndDate', 'IsActive'
    )
    Export-SnCsv -InputObject $dimAgentDay -Path (Join-Path $curatedDir 'DimAgentDay.csv') -ColumnNames @(
        'AgentKey', 'Date', 'IsAbsent'
    )
    Export-SnCsv -InputObject $dimTarget -Path (Join-Path $curatedDir 'DimTarget.csv') -ColumnNames @(
        'TicketType', 'Priority', 'ResponseTargetMin', 'ResolveTargetMin', 'ClockType'
    )
    Export-SnCsv -InputObject $configScore -Path (Join-Path $curatedDir 'ConfigScore.csv') -ColumnNames @(
        'Component', 'Weight', 'Direction', 'FloorOrCeiling', 'Target', 'MinSample'
    )
    Export-SnCsv -InputObject $validation -Path (Join-Path $DocsPath 'validation-sample.csv')

    $endedAt = [datetime]::UtcNow
    Write-SnLog -Level INFO -Message ("Invoke-SnTransform completed runId={0} FactTicket={1} elapsedSec={2}" -f `
            $runId, $factRows.Count, [int]($endedAt - $startedAt).TotalSeconds)

    return [pscustomobject]@{
        RunId              = $runId
        Status             = 'Success'
        FactTicketCount    = $factRows.Count
        ValidationCount    = $validation.Count
        DroppedBsi         = $incScope.DroppedBsiCount + $reqScope.DroppedBsiCount
        DroppedOffering    = $incScope.DroppedOfferingCount + $reqScope.DroppedOfferingCount
        FirstResponseDist  = $distText
        DataRoot           = $dataRootResolved
        StartedAtUtc       = $startedAt
        EndedAtUtc         = $endedAt
    }
}
