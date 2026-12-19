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
        then {table}_list.do?CSV with BRIEF scope filters (service_offering + BSI).
        AuthMode=Basic keeps the Table API path (Credential Manager).

        Related-row extracts (sc_task, journal, audit/metric) require batched IN
        queries that do not map cleanly to list.do URL limits; on Browser/ListDo
        they are skipped and logged as gaps (first-response / request attribution
        will be partial until a follow-up transport exists).

    .PARAMETER Mode
        Auto (default), Full, or Incremental.

    .PARAMETER ConfigRoot
        Optional config folder (defaults to repo config/).

    .PARAMETER DataRoot
        Optional data root override.

    .PARAMETER Credential
        Optional Basic-auth credential (tests / AuthMode=Basic).

    .PARAMETER Session
        Optional cookie session (Basic/Rest related helpers only). Ignored for
        AuthMode=Browser list.do ticket extract.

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
        $openedByExcludeName = Get-SnOpenedByExcludeName -Settings $Settings
        $openedByClause = New-SnOpenedByExclusionClause -OpenedByExcludeName $openedByExcludeName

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

        $ticketTables = @('incident', 'sc_req_item')
        $fetched = @{
            incident    = @()
            sc_req_item = @()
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
                -OpenedByClause $openedByClause `
                -AsOfUtc $startedAt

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

        if ($useListDo) {
            Write-SnLog -Level WARN -Message (
                'ListDo transport gap: sc_task, sys_journal_field, and sys_audit/metric_instance ' +
                'related extracts need batched IN queries that exceed practical list.do URL limits. ' +
                'Skipping related-row fetch; first-response and request-agent attribution will be ' +
                'partial until a follow-up path exists. Ticket scope filters still follow BRIEF ' +
                '(service_offering + BSI).'
            )
        }
        else {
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

        $paths = @{
            incident         = Join-Path $rawDir 'incident.csv'
            sc_req_item      = Join-Path $rawDir 'sc_req_item.csv'
            sc_task          = Join-Path $rawDir 'sc_task.csv'
            journal_comments = Join-Path $rawDir 'journal_comments.csv'
            state_changes    = Join-Path $rawDir 'state_changes.csv'
        }

        $mergedIncidents = Merge-SnRawRecords -Existing (Import-SnCsv -Path $paths.incident) `
            -Incoming $fetched['incident']
        $mergedReqItems = Merge-SnRawRecords -Existing (Import-SnCsv -Path $paths.sc_req_item) `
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

        $openedByFiltered = Select-SnOpenedByExcludedRawData `
            -Incidents $retained.Incidents `
            -ReqItems $retained.ReqItems `
            -Tasks $retained.Tasks `
            -Journals $retained.Journals `
            -StateChanges $retained.StateChanges `
            -OpenedByExcludeName $openedByExcludeName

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
    }
}
