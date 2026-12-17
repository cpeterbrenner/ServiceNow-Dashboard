#Requires -Version 7.4
function Invoke-SnExtract {
    <#
    .SYNOPSIS
        Extracts in-scope ServiceNow tickets and related rows into data/raw CSVs.

    .DESCRIPTION
        Resolves Auto/Full/Incremental mode, applies BSI company exclusion, pulls
        incident and sc_req_item plus related sc_task / journal / state-change rows,
        merges by sys_id into data/raw, applies HistoryMonths retention, advances
        watermarks only after successful writes, and appends a RunLog.csv row.

    .PARAMETER Mode
        Auto (default), Full, or Incremental.

    .PARAMETER ConfigRoot
        Optional config folder (defaults to repo config/).

    .PARAMETER DataRoot
        Optional data root override.

    .PARAMETER Credential
        Optional Basic-auth credential (tests / AuthMode=Basic). Prefer browser session.

    .PARAMETER Session
        Optional browser session from Connect-SnBrowserSession. When omitted and
        AuthMode=Browser (default), Chrome opens for interactive login.

    .PARAMETER Settings
        Optional settings object (skips Get-SnConfig settings load when provided
        with auth and -ConfigRoot as needed).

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
        [pscustomobject]$Settings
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

        $auth = Resolve-SnAuth -Settings $Settings -ConfigRoot $ConfigRoot -Session $Session -Credential $Credential
        $Session = $auth.Session
        $Credential = $auth.Credential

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
        Write-SnLog -Level INFO -Message "Invoke-SnExtract starting runId=$runId mode=$resolvedMode (requested=$Mode) auth=$($auth.AuthMode)"

        $existingWatermarks = Get-SnWatermarks -Path $watermarksPath
        if ($resolvedMode -eq 'Incremental') {
            if ([string]::IsNullOrWhiteSpace([string]$existingWatermarks.incident) -and
                [string]::IsNullOrWhiteSpace([string]$existingWatermarks.sc_req_item)) {
                throw 'Incremental mode requires watermarks.json with at least one ticket-table watermark.'
            }
        }

        $excludeParams = @{
            Settings       = $Settings
            StateDirectory = $stateDir
            ConfigRoot     = $ConfigRoot
        }
        if ($null -ne $Session) {
            $excludeParams['Session'] = $Session
        }
        if ($null -ne $Credential) {
            $excludeParams['Credential'] = $Credential
        }
        $exclude = Get-SnExcludedCompanies @excludeParams
        $bsiClause = [string]$exclude.Clause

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
                -AsOfUtc $startedAt

            $fields = Get-SnExtractFieldList -Table $table
            Write-SnLog -Level INFO -Message "Extracting $table mode=$tableMode"
            $fetched[$table] = @(Get-SnTableRecords @clientParams -Table $table -Query $query -Fields $fields)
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
        if ($ritmIds.Count -gt 0) {
            $tasks = @(Get-SnRecordsByIdBatch @clientParams -Table sc_task -IdField request_item `
                    -Ids $ritmIds -Fields (Get-SnExtractFieldList -Table sc_task))
        }

        $journals = @()
        if ($allTicketIds.Count -gt 0) {
            $journals = @(Get-SnRecordsByIdBatch @clientParams -Table sys_journal_field `
                    -IdField element_id -Ids $allTicketIds -ExtraQuery 'element=comments' `
                    -Fields (Get-SnExtractFieldList -Table sys_journal_field))
        }

        $stateChanges = @()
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

        # Write all raw files before advancing watermarks.
        Export-SnCsv -InputObject $retained.Incidents -Path $paths.incident
        Export-SnCsv -InputObject $retained.ReqItems -Path $paths.sc_req_item
        Export-SnCsv -InputObject $retained.Tasks -Path $paths.sc_task
        Export-SnCsv -InputObject $retained.Journals -Path $paths.journal_comments
        Export-SnCsv -InputObject $retained.StateChanges -Path $paths.state_changes

        $newIncidentWm = Get-SnMaxSysUpdatedOn -InputObject $fetched['incident'] `
            -Current ([string]$existingWatermarks.incident)
        $newReqItemWm = Get-SnMaxSysUpdatedOn -InputObject $fetched['sc_req_item'] `
            -Current ([string]$existingWatermarks.sc_req_item)

        # Prefer max against retained merged sets so watermarks never go backwards.
        $newIncidentWm = Get-SnMaxSysUpdatedOn -InputObject $retained.Incidents -Current $newIncidentWm
        $newReqItemWm = Get-SnMaxSysUpdatedOn -InputObject $retained.ReqItems -Current $newReqItemWm

        Save-SnWatermarks -Path $watermarksPath -Incident $newIncidentWm -ReqItem $newReqItemWm
        $watermarkSummary = "incident=$newIncidentWm;sc_req_item=$newReqItemWm"

        $rowCounts = [ordered]@{
            incident         = @($retained.Incidents).Count
            sc_req_item      = @($retained.ReqItems).Count
            sc_task          = @($retained.Tasks).Count
            journal_comments = @($retained.Journals).Count
            state_changes    = @($retained.StateChanges).Count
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
