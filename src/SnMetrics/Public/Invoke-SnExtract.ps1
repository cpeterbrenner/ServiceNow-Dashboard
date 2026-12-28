#Requires -Version 7.4
function Invoke-SnExtract {
    <#
    .SYNOPSIS
        Extracts in-scope ServiceNow tickets and related rows into data/raw CSVs.

    .DESCRIPTION
        Resolves Auto/Full/Incremental mode, applies BSI company exclusion and
        opened_by exclusion for Guest Guest, pulls
        incident and sc_req_item plus related sc_task / journal / state-change rows,
        merges by sys_id into data/raw, applies HistoryMonths retention, advances
        watermarks only after successful writes, and appends a RunLog.csv row.

        AuthMode=Browser (default) uses Chrome list.do?CSV download (same pattern as
        the working KPI Export-ServiceNow*.ps1 scripts): interactive login at /sp,
        then {table}_list.do?CSV with the service_offering scope filter. Company
        exclusions are applied after download so tickets with an empty company,
        including Guest Guest BSP New Hire tickets, are kept.
        After SSO, cookies from that Chrome session call the Table API for related
        rows (sc_task, journal comments, sys_audit/metric_instance). AuthMode=Basic
        keeps the Table API path (Credential Manager) for tickets and related rows.

        If the cookie session or related Table API calls fail, ticket extract still
        completes and a warning is logged; first-response and request-agent
        attribution are then partial.

    .PARAMETER Mode
        Auto (default), Full, or Incremental.

    .PARAMETER ConfigRoot
        Optional config folder (defaults to repo config/).

    .PARAMETER DataRoot
        Optional data root override.

    .PARAMETER Credential
        Optional Basic-auth credential (tests / AuthMode=Basic).

    .PARAMETER Session
        Optional cookie session. On AuthMode=Browser, tickets still use list.do;
        a captured or supplied session is used for related Table API pulls.

    .PARAMETER Settings
        Optional settings object (skips Get-SnConfig settings load when provided
        with auth and -ConfigRoot as needed).

    .PARAMETER SkipChromeLoginPrompt
        When AuthMode=Browser, skip the Read-Host pause after opening /sp (tests).

    .EXAMPLE
        Invoke-SnExtract -Mode Auto
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [ValidateSet('Auto', 'Full', 'Incremental')]
        [string]$Mode = 'Auto',

        [Parameter()]
        [string]$ConfigRoot,

        [Parameter()]
        [string]$DataRoot,

        [Parameter()]
        [pscredential]$Credential,

        [Parameter()]
        [pscustomobject]$Session,

        [Parameter()]
        [pscustomobject]$Settings,

        [Parameter()]
        [switch]$SkipChromeLoginPrompt
    )

    $startedAt = [datetime]::UtcNow
    $runId = [guid]::NewGuid().ToString('N')
    $resolvedMode = $null
    $rowsByTable = ''
    $watermarkSummary = ''
    $watermarksPath = $null
    $runLogPath = $null
    $status = 'Failed'
    $auth = $null
    $chromeLogin = $null

    try {
        if ($null -eq $Settings) {
            $configParams = @{}
            if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
                $configParams['ConfigRoot'] = $ConfigRoot
            }
            $config = Get-SnConfig @configParams
            $Settings = $config.Settings
            if ([string]::IsNullOrWhiteSpace($ConfigRoot)) {
                $ConfigRoot = $config.ConfigRoot
            }
        }

        $authMode = 'Browser'
        if ($null -ne $Credential) {
            $authMode = 'Basic'
        }
        elseif ($null -ne $Settings.PSObject.Properties['AuthMode'] -and
            -not [string]::IsNullOrWhiteSpace([string]$Settings.AuthMode)) {
            $authMode = [string]$Settings.AuthMode
        }

        $useListDo = ($authMode -eq 'Browser' -and $null -eq $Credential)

        if (-not $useListDo) {
            $auth = Resolve-SnAuth -Settings $Settings -ConfigRoot $ConfigRoot -Session $Session -Credential $Credential
            $Session = $auth.Session
            $Credential = $auth.Credential
            $authMode = $auth.AuthMode
        }

        $dataRootResolved = Resolve-SnDataRoot -Settings $Settings -DataRoot $DataRoot
        $rawDir = Join-Path $dataRootResolved 'raw'
        $stateDir = Join-Path $dataRootResolved 'state'
        $curatedDir = Join-Path $dataRootResolved 'curated'
        foreach ($dir in @($rawDir, $stateDir, $curatedDir)) {
            if (-not (Test-Path -LiteralPath $dir)) {
                New-Item -ItemType Directory -Path $dir -Force | Out-Null
            }
        }

        $watermarksPath = Join-Path $stateDir 'watermarks.json'
        $runLogPath = Join-Path $curatedDir 'RunLog.csv'
        $accessPath = Join-Path $stateDir 'access.json'

        $resolvedMode = Resolve-SnExtractMode -Mode $Mode -WatermarksPath $watermarksPath
        $transportLabel = if ($useListDo) { 'ListDo' } else { 'Rest' }
        Write-SnLog -Level INFO -Message "Invoke-SnExtract starting runId=$runId mode=$resolvedMode (requested=$Mode) auth=$authMode transport=$transportLabel"

        $existingWatermarks = Get-SnWatermarks -Path $watermarksPath
        if ($resolvedMode -eq 'Incremental') {
            if ([string]::IsNullOrWhiteSpace([string]$existingWatermarks.incident) -and
                [string]::IsNullOrWhiteSpace([string]$existingWatermarks.sc_req_item)) {
                throw 'Incremental mode requires watermarks.json with at least one ticket-table watermark.'
            }
        }

        $csvTimeoutSec = 600
        if ($null -ne $Settings.PSObject.Properties['CsvDownloadTimeoutSec'] -and
            [int]$Settings.CsvDownloadTimeoutSec -gt 0) {
            $csvTimeoutSec = [int]$Settings.CsvDownloadTimeoutSec
        }

        $profileDir = $null
        if ($useListDo) {
            $loginParams = @{
                InstanceUrl = [string]$Settings.InstanceUrl
            }
            if ($SkipChromeLoginPrompt) {
                $loginParams['SkipPrompt'] = $true
            }
            $chromeLogin = Request-SnChromeLogin @loginParams
            $profileDir = Get-SnChromeLoginProfileDirectory -Login $chromeLogin
            if ($null -eq $Session) {
                $debugPort = $null
                foreach ($item in @($chromeLogin)) {
                    if ($null -ne $item -and $null -ne $item.PSObject.Properties['DebugPort'] -and
                        $null -ne $item.DebugPort) {
                        $debugPort = [int]$item.DebugPort
                        break
                    }
                }
                if ($null -ne $debugPort -and $debugPort -gt 0) {
                    try {
                        $cookieTimeout = 300
                        if ($null -ne $Settings.PSObject.Properties['BrowserLoginTimeoutSec'] -and
                            [int]$Settings.BrowserLoginTimeoutSec -gt 0) {
                            $cookieTimeout = [int]$Settings.BrowserLoginTimeoutSec
                        }
                        $cookiePoll = 2
                        if ($null -ne $Settings.PSObject.Properties['BrowserLoginPollSeconds'] -and
                            [int]$Settings.BrowserLoginPollSeconds -gt 0) {
                            $cookiePoll = [int]$Settings.BrowserLoginPollSeconds
                        }
                        $Session = Get-SnChromeCookieSession -InstanceUrl ([string]$Settings.InstanceUrl) `
                            -DebugPort $debugPort -ProfileDirectory $profileDir `
                            -TimeoutSec $cookieTimeout -PollSeconds $cookiePoll
                    }
                    catch {
                        Write-SnLog -Level WARN -Message (
                            'Could not capture a Chrome cookie session for related-row Table API pulls: ' +
                            $_.Exception.Message
                        )
                    }
                }
            }
        }

        $excludeParams = @{
            Settings       = $Settings
            StateDirectory = $stateDir
            ConfigRoot     = $ConfigRoot
        }
        if ($useListDo) {
            $excludeParams['Transport'] = 'ListDo'
            $excludeParams['ProfileDirectory'] = $profileDir
            $excludeParams['CsvTimeoutSec'] = $csvTimeoutSec
        }
        else {
            $excludeParams['Transport'] = 'Rest'
            if ($null -ne $Session) {
                $excludeParams['Session'] = $Session
            }
            if ($null -ne $Credential) {
                $excludeParams['Credential'] = $Credential
            }
        }
        $exclude = Get-SnExcludedCompanies @excludeParams
        $bsiClause = [string]$exclude.Clause
        # List.do company.name NOT LIKE drops empty-company tickets. Omit it and
        # apply company exclusions after download, keeping empty company.
        if ($useListDo) {
            $bsiClause = ''
        }
        $openedByExcludeName = Get-SnOpenedByExcludeName -Settings $Settings
        $openedByKeepShortDescription = Get-SnOpenedByKeepShortDescription -Settings $Settings

        $clientParams = @{
            Settings = $Settings
        }
        if ($null -ne $Session) {
            $clientParams['Session'] = $Session
        }
        if ($null -ne $Credential) {
            $clientParams['Credential'] = $Credential
        }
        if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
            $clientParams['ConfigRoot'] = $ConfigRoot
        }

        if ($useListDo -and $null -ne $Session) {
            try {
                $accessParams = @{
                    Session  = $Session
                    Settings = $Settings
                    DataRoot = $dataRootResolved
                }
                if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
                    $accessParams['ConfigRoot'] = $ConfigRoot
                }
                $null = Test-SnAccess @accessParams
            }
            catch {
                Write-SnLog -Level WARN -Message (
                    'Test-SnAccess with the Chrome cookie session failed; state-change source may be skipped: ' +
                    $_.Exception.Message
                )
            }
        }

        $ticketTables = @('incident', 'sc_req_item')
        $fetched = @{
            incident    = @()
            sc_req_item = @()
        }
        $downloadIds = @{
            incident    = @()
            sc_req_item = @()
        }
        $downloadCounts = @{
            incident    = 0
            sc_req_item = 0
        }
        $downloadQueries = @{
            incident    = ''
            sc_req_item = ''
        }

        foreach ($table in $ticketTables) {
            $wm = $null
            if ($table -eq 'incident') {
                $wm = $existingWatermarks.incident
            }
            else {
                $wm = $existingWatermarks.sc_req_item
            }

            $tableMode = $resolvedMode
            if ($resolvedMode -eq 'Incremental' -and [string]::IsNullOrWhiteSpace([string]$wm)) {
                Write-SnLog -Level WARN -Message "No watermark for $table; using Full query for this table."
                $tableMode = 'Full'
            }

            $query = New-SnTicketQuery -Mode $tableMode `
                -ServiceOfferingName ([string]$Settings.ServiceOfferingName) `
                -HistoryMonths ([int]$Settings.HistoryMonths) `
                -WatermarkUtc $wm `
                -OverlapMinutes ([int]$Settings.IncrementalOverlapMinutes) `
                -BsiClause $bsiClause `
                -AsOfUtc $startedAt
            # List.do name filters are unreliable; drop excluded openers after download.
            if (-not $useListDo) {
                $query = Add-SnOpenedByExclusionQuery -Query $query `
                    -OpenedByExcludeName $openedByExcludeName `
                    -KeepShortDescription $openedByKeepShortDescription
            }

            $fields = Get-SnExtractFieldList -Table $table
            Write-SnLog -Level INFO -Message "Extracting $table mode=$tableMode transport=$transportLabel queryLen=$($query.Length)"
            Write-SnLog -Level DEBUG -Message "Extract query $table`: $query"

            if ($useListDo) {
                $stagingPath = Join-Path $rawDir ("${table}.listdo.staging.csv")
                $fetched[$table] = @(
                    Invoke-SnListDoCsvExport `
                        -InstanceUrl ([string]$Settings.InstanceUrl) `
                        -Table $table `
                        -Query $query `
                        -Fields $fields `
                        -DestinationPath $stagingPath `
                        -ProfileDirectory $profileDir `
                        -TimeoutSec $csvTimeoutSec
                )
            }
            else {
                $fetched[$table] = @(Get-SnTableRecords @clientParams -Table $table -Query $query -Fields $fields)
            }
            Write-SnLog -Level INFO -Message "Fetched $($fetched[$table].Count) $table rows"
            $downloadCounts[$table] = @($fetched[$table]).Count
            $downloadIds[$table] = @(
                $fetched[$table] |
                    ForEach-Object { [string]$_.sys_id } |
                    Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
            )
            $downloadQueries[$table] = $query
            if ($useListDo) {
                if ($table -eq 'incident') {
                    $companyFiltered = Select-SnCompanyExcludedRawData `
                        -Incidents $fetched[$table] -Settings $Settings
                    $fetched[$table] = @($companyFiltered.Incidents)
                    $droppedCompany = $companyFiltered.DroppedIncidentCount
                }
                else {
                    $companyFiltered = Select-SnCompanyExcludedRawData `
                        -ReqItems $fetched[$table] -Settings $Settings
                    $fetched[$table] = @($companyFiltered.ReqItems)
                    $droppedCompany = $companyFiltered.DroppedReqItemCount
                }
                Write-SnLog -Level INFO -Message "Company exclusion dropped $droppedCompany $table rows"
            }
        }

        $incidentIds = @(
            $fetched['incident'] |
                ForEach-Object { [string]$_.sys_id } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        )
        $ritmIds = @(
            $fetched['sc_req_item'] |
                ForEach-Object { [string]$_.sys_id } |
                Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        )
        $allTicketIds = @($incidentIds + $ritmIds | Select-Object -Unique)

        $tasks = @()
        $journals = @()
        $stateChanges = @()

        $canFetchRelated = (-not $useListDo) -or ($null -ne $Session)
        if (-not $canFetchRelated) {
            Write-SnLog -Level WARN -Message (
                'Skipping related-row fetch (sc_task, sys_journal_field, sys_audit/metric_instance): ' +
                'no Chrome cookie session for Table API. First-response and request-agent attribution will be partial. ' +
                'Ticket scope filters still follow BRIEF (service_offering + BSI).'
            )
        }
        else {
            try {
                if ($ritmIds.Count -gt 0) {
                    $tasks = @(Get-SnRecordsByIdBatch @clientParams -Table sc_task -IdField request_item `
                            -Ids $ritmIds -Fields (Get-SnExtractFieldList -Table sc_task))
                }

                if ($allTicketIds.Count -gt 0) {
                    $journals = @(Get-SnRecordsByIdBatch @clientParams -Table sys_journal_field `
                            -IdField element_id -Ids $allTicketIds -ExtraQuery 'element=comments' `
                            -Fields (Get-SnExtractFieldList -Table sys_journal_field))
                }

                $stateSource = Get-SnStateChangeSource -AccessPath $accessPath
                if ($null -ne $stateSource -and $allTicketIds.Count -gt 0) {
                    if ($stateSource -eq 'sys_audit') {
                        $stateChanges = @(Get-SnRecordsByIdBatch @clientParams -Table sys_audit `
                                -IdField documentkey -Ids $allTicketIds -ExtraQuery 'fieldname=state' `
                                -Fields (Get-SnExtractFieldList -Table sys_audit))
                    }
                    else {
                        $stateChanges = @(Get-SnRecordsByIdBatch @clientParams -Table metric_instance `
                                -IdField id -Ids $allTicketIds `
                                -Fields (Get-SnExtractFieldList -Table metric_instance))
                    }
                    Write-SnLog -Level INFO -Message "Fetched $($stateChanges.Count) state-change rows from $stateSource"
                }
            }
            catch {
                if ($useListDo) {
                    Write-SnLog -Level WARN -Message (
                        'Related-row Table API fetch failed; keeping ticket extract. First-response and request-agent attribution will be partial: ' +
                        $_.Exception.Message
                    )
                    $tasks = @()
                    $journals = @()
                    $stateChanges = @()
                }
                else {
                    throw
                }
            }
        }

        $paths = @{
            incident         = Join-Path $rawDir 'incident.csv'
            sc_req_item      = Join-Path $rawDir 'sc_req_item.csv'
            sc_task          = Join-Path $rawDir 'sc_task.csv'
            journal_comments = Join-Path $rawDir 'journal_comments.csv'
            state_changes    = Join-Path $rawDir 'state_changes.csv'
        }

        $existingIncidents = @(Import-SnCsv -Path $paths.incident)
        $existingReqItems = @(Import-SnCsv -Path $paths.sc_req_item)

        if ($resolvedMode -eq 'Full') {
            $missingParams = @{
                Mode                   = 'Full'
                Settings               = $Settings
                OpenedByExcludeName    = $openedByExcludeName
                KeepShortDescription   = $openedByKeepShortDescription
            }
            if ($null -ne $Session) { $missingParams['Session'] = $Session }
            if ($null -ne $Credential) { $missingParams['Credential'] = $Credential }

            $missingIncidents = Update-SnMissingOpenTickets @missingParams -Table incident `
                -StoredRows $existingIncidents -DownloadedSysIds $downloadIds['incident'] `
                -DownloadCount ([int]$downloadCounts['incident']) -Query ([string]$downloadQueries['incident'])
            $missingReqItems = Update-SnMissingOpenTickets @missingParams -Table sc_req_item `
                -StoredRows $existingReqItems -DownloadedSysIds $downloadIds['sc_req_item'] `
                -DownloadCount ([int]$downloadCounts['sc_req_item']) -Query ([string]$downloadQueries['sc_req_item'])

            if (@($missingIncidents.RowsToMerge).Count -gt 0) {
                $fetched['incident'] = @($fetched['incident']) + @($missingIncidents.RowsToMerge)
            }
            if (@($missingReqItems.RowsToMerge).Count -gt 0) {
                $fetched['sc_req_item'] = @($fetched['sc_req_item']) + @($missingReqItems.RowsToMerge)
            }

            $dropIncidentIds = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::OrdinalIgnoreCase
            )
            foreach ($id in @($missingIncidents.DropSysIds)) {
                if (-not [string]::IsNullOrWhiteSpace([string]$id)) {
                    [void]$dropIncidentIds.Add([string]$id)
                }
            }
            $dropReqIds = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::OrdinalIgnoreCase
            )
            foreach ($id in @($missingReqItems.DropSysIds)) {
                if (-not [string]::IsNullOrWhiteSpace([string]$id)) {
                    [void]$dropReqIds.Add([string]$id)
                }
            }
            $existingIncidents = @(
                $existingIncidents | Where-Object {
                    $id = [string]$_.sys_id
                    [string]::IsNullOrWhiteSpace($id) -or -not $dropIncidentIds.Contains($id)
                }
            )
            $existingReqItems = @(
                $existingReqItems | Where-Object {
                    $id = [string]$_.sys_id
                    [string]::IsNullOrWhiteSpace($id) -or -not $dropReqIds.Contains($id)
                }
            )
        }

        $mergedIncidents = Merge-SnRawRecords -Existing $existingIncidents `
            -Incoming $fetched['incident']
        $mergedReqItems = Merge-SnRawRecords -Existing $existingReqItems `
            -Incoming $fetched['sc_req_item']
        $mergedTasks = Merge-SnRawRecords -Existing (Import-SnCsv -Path $paths.sc_task) `
            -Incoming $tasks
        $mergedJournals = Merge-SnRawRecords -Existing (Import-SnCsv -Path $paths.journal_comments) `
            -Incoming $journals
        $mergedState = Merge-SnRawRecords -Existing (Import-SnCsv -Path $paths.state_changes) `
            -Incoming $stateChanges

        $retained = Select-SnRetainedRawData `
            -Incidents $mergedIncidents `
            -ReqItems $mergedReqItems `
            -Tasks $mergedTasks `
            -Journals $mergedJournals `
            -StateChanges $mergedState `
            -HistoryMonths ([int]$Settings.HistoryMonths) `
            -AsOfUtc $startedAt

        Write-SnLog -Level INFO -Message ("Retention dropped incidents={0} ritm={1}" -f `
                $retained.DroppedIncidentCount, $retained.DroppedReqItemCount)

        $companyFiltered = Select-SnCompanyExcludedRawData `
            -Incidents $retained.Incidents `
            -ReqItems $retained.ReqItems `
            -Tasks $retained.Tasks `
            -Journals $retained.Journals `
            -StateChanges $retained.StateChanges `
            -Settings $Settings

        Write-SnLog -Level INFO -Message ("Company exclusion dropped incidents={0} ritm={1}" -f `
                $companyFiltered.DroppedIncidentCount, $companyFiltered.DroppedReqItemCount)

        $openedByFiltered = Select-SnOpenedByExcludedRawData `
            -Incidents $companyFiltered.Incidents `
            -ReqItems $companyFiltered.ReqItems `
            -Tasks $companyFiltered.Tasks `
            -Journals $companyFiltered.Journals `
            -StateChanges $companyFiltered.StateChanges `
            -OpenedByExcludeName $openedByExcludeName `
            -KeepShortDescription $openedByKeepShortDescription

        Write-SnLog -Level INFO -Message ("Opened-by exclusion dropped incidents={0} ritm={1}" -f `
                $openedByFiltered.DroppedIncidentCount, $openedByFiltered.DroppedReqItemCount)

        # Write all raw files before advancing watermarks.
        Export-SnCsv -InputObject $openedByFiltered.Incidents -Path $paths.incident
        Export-SnCsv -InputObject $openedByFiltered.ReqItems -Path $paths.sc_req_item
        Export-SnCsv -InputObject $openedByFiltered.Tasks -Path $paths.sc_task
        Export-SnCsv -InputObject $openedByFiltered.Journals -Path $paths.journal_comments
        Export-SnCsv -InputObject $openedByFiltered.StateChanges -Path $paths.state_changes

        $newIncidentWm = Get-SnMaxSysUpdatedOn -InputObject $fetched['incident'] `
            -Current ([string]$existingWatermarks.incident)
        $newReqItemWm = Get-SnMaxSysUpdatedOn -InputObject $fetched['sc_req_item'] `
            -Current ([string]$existingWatermarks.sc_req_item)

        # Prefer max against retained merged sets so watermarks never go backwards.
        $newIncidentWm = Get-SnMaxSysUpdatedOn -InputObject $openedByFiltered.Incidents -Current $newIncidentWm
        $newReqItemWm = Get-SnMaxSysUpdatedOn -InputObject $openedByFiltered.ReqItems -Current $newReqItemWm

        Save-SnWatermarks -Path $watermarksPath -Incident $newIncidentWm -ReqItem $newReqItemWm
        $watermarkSummary = "incident=$newIncidentWm;sc_req_item=$newReqItemWm"

        $rowCounts = [ordered]@{
            incident         = @($openedByFiltered.Incidents).Count
            sc_req_item      = @($openedByFiltered.ReqItems).Count
            sc_task          = @($openedByFiltered.Tasks).Count
            journal_comments = @($openedByFiltered.Journals).Count
            state_changes    = @($openedByFiltered.StateChanges).Count
        }
        $rowsByTable = (
            $rowCounts.GetEnumerator() |
                ForEach-Object { "$($_.Key)=$($_.Value)" }
        ) -join ';'

        $status = 'Success'
        $endedAt = [datetime]::UtcNow
        Write-SnRunLog -Path $runLogPath -RunId $runId -StartedAtUtc $startedAt -EndedAtUtc $endedAt `
            -Mode $resolvedMode -RowsByTable $rowsByTable -Status Success -WatermarkUtc $watermarkSummary

        Write-SnLog -Level INFO -Message "Invoke-SnExtract completed runId=$runId status=Success rows=$rowsByTable"

        return [pscustomobject]@{
            RunId          = $runId
            Mode           = $resolvedMode
            Status         = $status
            RowsByTable    = $rowsByTable
            WatermarkUtc   = $watermarkSummary
            StartedAtUtc   = $startedAt
            EndedAtUtc     = $endedAt
            DataRoot       = $dataRootResolved
            Transport      = $transportLabel
        }
    }
    catch {
        $endedAt = [datetime]::UtcNow
        $message = $_.Exception.Message
        Write-SnLog -Level ERROR -Message "Invoke-SnExtract failed runId=${runId}: $message"

        if (-not [string]::IsNullOrWhiteSpace($runLogPath)) {
            try {
                $modeForLog = if ($resolvedMode) { $resolvedMode } else { $Mode }
                Write-SnRunLog -Path $runLogPath -RunId $runId -StartedAtUtc $startedAt -EndedAtUtc $endedAt `
                    -Mode $modeForLog -RowsByTable $rowsByTable -Status Failed -WatermarkUtc ''
            }
            catch {
                Write-SnLog -Level WARN -Message "Could not write Failed RunLog row: $($_.Exception.Message)"
            }
        }

        throw
    }
    finally {
        if ($null -ne $auth -and $auth.OwnsSession -and $null -ne $auth.Session) {
            Disconnect-SnBrowserSession -Session $auth.Session
        }
        elseif ($null -ne $Session) {
            if ($null -ne $Session.PSObject.Properties['CookieHeader']) {
                $Session.CookieHeader = $null
            }
            if ($null -ne $Session.PSObject.Properties['UserToken']) {
                $Session.UserToken = $null
            }
        }
    }
}
