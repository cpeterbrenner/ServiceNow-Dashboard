#Requires -Version 7.4
function Invoke-SnReconciliation {
    <#
    .SYNOPSIS
        Reconciles ServiceNow counts with FactTicket and runs DQ checks.

    .DESCRIPTION
        For each of the last six full months and each ticket table (incident,
        sc_req_item), compares opened and resolved counts to FactTicket.csv.
        AuthMode=Browser (default) uses Chrome list.do CSV counts (same pattern as
        extract). AuthMode=Basic uses the Aggregate (stats) API.
        Differences over 1% are FAIL. Also runs FactTicket data-quality checks.
        Writes data/curated/Reconciliation.csv and returns a summary object.

    .PARAMETER ConfigRoot
        Optional config folder.

    .PARAMETER DataRoot
        Optional data root override.

    .PARAMETER Settings
        Optional settings object (tests).

    .PARAMETER Credential
        Optional Basic-auth credential (tests / AuthMode=Basic).

    .PARAMETER Session
        Optional browser cookie session for Aggregate API (Rest path).

    .PARAMETER MonthCount
        Number of full months (default 6).

    .PARAMETER MaxDiffPercent
        Aggregate/ListDo vs Fact failure threshold (default 1).

    .PARAMETER AsOfUtc
        Reference time for month windows (tests).

    .PARAMETER SkipChromeLoginPrompt
        Skip Read-Host after opening Chrome (tests / already signed in).

    .EXAMPLE
        Invoke-SnReconciliation
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [string]$ConfigRoot,

        [Parameter()]
        [string]$DataRoot,

        [Parameter()]
        [pscustomobject]$Settings,

        [Parameter()]
        [pscredential]$Credential,

        [Parameter()]
        [pscustomobject]$Session,

        [Parameter()]
        [ValidateRange(1, 24)]
        [int]$MonthCount = 6,

        [Parameter()]
        [ValidateRange(0, 100)]
        [double]$MaxDiffPercent = 1.0,

        [Parameter()]
        [datetime]$AsOfUtc = [datetime]::UtcNow,

        [Parameter()]
        [switch]$SkipChromeLoginPrompt
    )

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
        $rosterKeys = @($config.Roster | ForEach-Object { [string]$_.UserSysId })
    }
    else {
        $rosterKeys = @()
        if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
            try {
                $cfg = Get-SnConfig -ConfigRoot $ConfigRoot
                $rosterKeys = @($cfg.Roster | ForEach-Object { [string]$_.UserSysId })
            }
            catch {
                Write-SnLog -Level WARN -Message "Could not load roster from ConfigRoot for DQ: $($_.Exception.Message)"
            }
        }
    }

    $authMode = 'Browser'
    if ($null -ne $Credential) {
        $authMode = 'Basic'
    }
    elseif ($null -ne $Session) {
        $authMode = 'Browser'
    }
    elseif ($null -ne $Settings.PSObject.Properties['AuthMode'] -and
        -not [string]::IsNullOrWhiteSpace([string]$Settings.AuthMode)) {
        $authMode = [string]$Settings.AuthMode
    }

    $useListDo = ($authMode -eq 'Browser' -and $null -eq $Credential -and $null -eq $Session)
    $auth = $null
    $chromeLogin = $null
    $profileDir = $null
    $stateStyle = 'Value'

    $dataRootResolved = Resolve-SnDataRoot -Settings $Settings -DataRoot $DataRoot
    $curatedDir = Join-Path $dataRootResolved 'curated'
    $stateDir = Join-Path $dataRootResolved 'state'
    $factPath = Join-Path $curatedDir 'FactTicket.csv'
    $dimAgentPath = Join-Path $curatedDir 'DimAgent.csv'
    $outPath = Join-Path $curatedDir 'Reconciliation.csv'
    $stagingDir = Join-Path $stateDir 'recon-staging'

    if (-not (Test-Path -LiteralPath $factPath)) {
        throw "FactTicket.csv not found at '$factPath'. Run Invoke-SnTransform before reconciliation."
    }

    $csvTimeoutSec = 600
    if ($null -ne $Settings.PSObject.Properties['CsvDownloadTimeoutSec'] -and
        [int]$Settings.CsvDownloadTimeoutSec -gt 0) {
        $csvTimeoutSec = [int]$Settings.CsvDownloadTimeoutSec
    }

    try {
        if ($useListDo) {
            # Encoded queries need numeric state codes; BSI exclusion is applied
            # client-side in Get-SnListDoCount (list.do NOT LIKE on company.name is unreliable).
            $stateStyle = 'Value'
            $loginParams = @{
                InstanceUrl = [string]$Settings.InstanceUrl
            }
            if ($SkipChromeLoginPrompt) {
                $loginParams['SkipPrompt'] = $true
            }
            $chromeLogin = Request-SnChromeLogin @loginParams
            $profileDir = Get-SnChromeLoginProfileDirectory -Login $chromeLogin
            if (-not (Test-Path -LiteralPath $stagingDir)) {
                New-Item -ItemType Directory -Path $stagingDir -Force | Out-Null
            }
            Write-SnLog -Level INFO -Message "Reconciliation transport=ListDo (Chrome CSV counts; BSI filtered client-side)"
        }
        else {
            $auth = Resolve-SnAuth -Settings $Settings -ConfigRoot $ConfigRoot -Session $Session -Credential $Credential
            $Session = $auth.Session
            $Credential = $auth.Credential
            Write-SnLog -Level INFO -Message "Reconciliation transport=Rest Aggregate auth=$($auth.AuthMode)"
        }

        Write-SnLog -Level INFO -Message "Reconciliation starting; FactTicket=$factPath"

        $factTickets = @(Import-SnCsv -Path $factPath)
        Write-SnLog -Level INFO -Message "Loaded $($factTickets.Count) FactTicket rows."

        $dimAgents = @(Import-SnCsv -Path $dimAgentPath)
        if ($dimAgents.Count -gt 0) {
            $rosterKeys = @($dimAgents | ForEach-Object { [string]$_.AgentKey })
        }

        $excludeParams = @{
            Settings       = $Settings
            StateDirectory = $stateDir
        }
        if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
            $excludeParams['ConfigRoot'] = $ConfigRoot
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
        $excluded = Get-SnExcludedCompanies @excludeParams
        # ListDo: omit broken company.name NOT LIKE from the query; count path filters BSI locally.
        $bsiClause = if ($useListDo) { '' } else { [string]$excluded.Clause }
        $companyExcludePrefix = [string]$Settings.CompanyExcludePrefix
        $companyExcludeContains = @(Get-SnCompanyExcludeContains -Settings $Settings)
        $openedByExcludeName = Get-SnOpenedByExcludeName -Settings $Settings
        $openedByKeepShortDescription = Get-SnOpenedByKeepShortDescription -Settings $Settings

        $months = @(Get-SnReconciliationMonths -MonthCount $MonthCount -AsOfUtc $AsOfUtc)
        $tableMap = @(
            [pscustomobject]@{ Table = 'incident'; TicketType = 'Incident' }
            [pscustomobject]@{ Table = 'sc_req_item'; TicketType = 'Request' }
        )
        $metrics = @('Opened', 'Resolved')

        # Fact OpenedDate/EndDate are Eastern calendar days; API bounds must use the
        # UTC instants of those Eastern midnights (not UTC midnights).
        $tzId = 'Eastern Standard Time'
        if ($null -ne $Settings.PSObject.Properties['TimeZoneId'] -and
            -not [string]::IsNullOrWhiteSpace([string]$Settings.TimeZoneId)) {
            $tzId = [string]$Settings.TimeZoneId
        }

        $historyMonths = 12
        if ($null -ne $Settings.PSObject.Properties['HistoryMonths'] -and
            [int]$Settings.HistoryMonths -gt 0) {
            $historyMonths = [int]$Settings.HistoryMonths
        }
        $openedSinceDate = $AsOfUtc.ToUniversalTime().AddMonths(-1 * $historyMonths).ToString(
            'yyyy-MM-dd',
            [System.Globalization.CultureInfo]::InvariantCulture
        )

        $results = [System.Collections.Generic.List[object]]::new()
        $totalChecks = $months.Count * $tableMap.Count * $metrics.Count
        $checkIndex = 0

        foreach ($month in $months) {
            $startLocal = [datetime]::ParseExact(
                "$($month.StartDate) 00:00:00",
                'yyyy-MM-dd HH:mm:ss',
                [System.Globalization.CultureInfo]::InvariantCulture
            )
            $endLocal = [datetime]::ParseExact(
                "$($month.EndDateExclusive) 00:00:00",
                'yyyy-MM-dd HH:mm:ss',
                [System.Globalization.CultureInfo]::InvariantCulture
            )
            $startUtcBound = ConvertFrom-SnEasternDateTime -EasternDateTime $startLocal -TimeZoneId $tzId
            $endUtcBound = ConvertFrom-SnEasternDateTime -EasternDateTime $endLocal -TimeZoneId $tzId
            $startTime = $startUtcBound.ToString('HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
            $endTime = $endUtcBound.ToString('HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
            $startDateUtc = $startUtcBound.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
            $endDateUtc = $endUtcBound.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)

            foreach ($tm in $tableMap) {
                foreach ($metric in $metrics) {
                    $checkIndex++
                    $queryParams = @{
                        Table                 = $tm.Table
                        Metric                = $metric
                        ServiceOfferingName   = [string]$Settings.ServiceOfferingName
                        MonthStartDate        = $startDateUtc
                        MonthEndExclusiveDate = $endDateUtc
                        MonthStartTime        = $startTime
                        MonthEndExclusiveTime = $endTime
                        BsiClause             = $bsiClause
                        StateStyle            = $stateStyle
                    }
                    if ($metric -eq 'Resolved') {
                        $queryParams['OpenedSinceDate'] = $openedSinceDate
                    }
                    $query = New-SnReconciliationQuery @queryParams
                    if (-not $useListDo) {
                        $query = Add-SnOpenedByExclusionQuery -Query $query `
                            -OpenedByExcludeName $openedByExcludeName `
                            -KeepShortDescription $openedByKeepShortDescription
                    }

                    Write-SnLog -Level INFO -Message (
                        "Count {0}/{1} {2} {3} {4}" -f `
                            $checkIndex, $totalChecks, $month.MonthKey, $tm.Table, $metric
                    )

                    if ($useListDo) {
                        $stagingPath = Join-Path $stagingDir ("{0}_{1}_{2}.csv" -f $tm.Table, $metric, $month.MonthKey)
                        $listDoParams = @{
                            InstanceUrl          = [string]$Settings.InstanceUrl
                            Table                = $tm.Table
                            Query                = $query
                            DestinationPath      = $stagingPath
                            ProfileDirectory     = $profileDir
                            TimeoutSec           = $csvTimeoutSec
                            CompanyExcludePrefix   = $companyExcludePrefix
                            CompanyExcludeContains = $companyExcludeContains
                            OpenedByExcludeName    = $openedByExcludeName
                            KeepShortDescription   = $openedByKeepShortDescription
                        }
                        $apiCount = Get-SnListDoCount @listDoParams
                    }
                    else {
                        $aggParams = @{
                            Table    = $tm.Table
                            Query    = $query
                            Settings = $Settings
                        }
                        if ($null -ne $Session) {
                            $aggParams['Session'] = $Session
                        }
                        if ($null -ne $Credential) {
                            $aggParams['Credential'] = $Credential
                        }
                        $apiCount = Get-SnAggregateCount @aggParams
                    }

                    $factCount = 0
                    if ($metric -eq 'Opened') {
                        $factCount = @(
                            $factTickets | Where-Object {
                                [string]$_.TicketType -eq $tm.TicketType -and
                                -not [string]::IsNullOrWhiteSpace([string]$_.OpenedDate) -and
                                [string]$_.OpenedDate -ge $month.StartDate -and
                                [string]$_.OpenedDate -lt $month.EndDateExclusive
                            }
                        ).Count
                    }
                    else {
                        $factCount = @(
                            $factTickets | Where-Object {
                                [string]$_.TicketType -eq $tm.TicketType -and
                                [string]$_.IsResolved -eq '1' -and
                                -not [string]::IsNullOrWhiteSpace([string]$_.EndDate) -and
                                [string]$_.EndDate -ge $month.StartDate -and
                                [string]$_.EndDate -lt $month.EndDateExclusive
                            }
                        ).Count
                    }

                    $cmp = Measure-SnCountDifference -ApiCount $apiCount -FactCount $factCount `
                        -MaxDiffPercent $MaxDiffPercent

                    $msg = if ($cmp.Status -eq 'FAIL') {
                        "Difference $($cmp.DiffPct)% exceeds ${MaxDiffPercent}% (API=$apiCount Fact=$factCount)."
                    }
                    else {
                        "Within ${MaxDiffPercent}% (API=$apiCount Fact=$factCount)."
                    }

                    $results.Add([pscustomobject]@{
                            CheckType  = $metric
                            CheckName  = "$metric|$($tm.Table)|$($month.MonthKey)"
                            MonthKey   = $month.MonthKey
                            Table      = $tm.Table
                            TicketType = $tm.TicketType
                            ApiCount   = $cmp.ApiCount
                            FactCount  = $cmp.FactCount
                            DiffAbs    = $cmp.DiffAbs
                            DiffPct    = $cmp.DiffPct
                            Status     = $cmp.Status
                            Message    = $msg
                        })
                }
            }
        }

        $dq = @(
            Test-FactTicketDataQuality -FactTickets $factTickets `
                -CompanyExcludePrefix ([string]$Settings.CompanyExcludePrefix) `
                -CompanyExcludeContains @(Get-SnCompanyExcludeContains -Settings $Settings) `
                -RosterAgentKeys $rosterKeys
        )
        foreach ($row in $dq) {
            $results.Add($row)
        }

        Export-SnCsv -InputObject $results.ToArray() -Path $outPath
        Write-SnLog -Level INFO -Message "Wrote reconciliation results to $outPath"

        $failCount = @($results | Where-Object { $_.Status -eq 'FAIL' }).Count
        $passCount = @($results | Where-Object { $_.Status -eq 'PASS' }).Count
        $infoCount = @($results | Where-Object { $_.Status -eq 'INFO' }).Count

        Write-Host ''
        Write-Host '=== Reconciliation summary ==='
        Write-Host ("PASS={0}  FAIL={1}  INFO={2}  total={3}" -f $passCount, $failCount, $infoCount, $results.Count)
        Write-Host ("Output: {0}" -f $outPath)
        Write-Host ''
        $results |
            Sort-Object Status, CheckType, MonthKey, Table |
            Format-Table -AutoSize CheckType, MonthKey, Table, ApiCount, FactCount, DiffPct, Status |
            Out-String |
            Write-Host

        if ($failCount -gt 0) {
            Write-SnLog -Level ERROR -Message "Reconciliation finished with $failCount FAIL check(s)."
        }
        else {
            Write-SnLog -Level INFO -Message 'Reconciliation finished with no FAIL checks.'
        }

        [pscustomobject]@{
            Results     = $results.ToArray()
            Path        = $outPath
            FailCount   = $failCount
            PassCount   = $passCount
            InfoCount   = $infoCount
            HasFailures = ($failCount -gt 0)
            DataRoot    = $dataRootResolved
            Transport   = $(if ($useListDo) { 'ListDo' } else { 'Rest' })
        }
    }
    finally {
        if ($null -ne $auth -and $auth.OwnsSession -and $null -ne $auth.Session) {
            Disconnect-SnBrowserSession -Session $auth.Session
        }
    }
}
