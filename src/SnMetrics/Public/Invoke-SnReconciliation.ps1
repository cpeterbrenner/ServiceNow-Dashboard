#Requires -Version 7.4
function Invoke-SnReconciliation {
    <#
    .SYNOPSIS
        Reconciles ServiceNow Aggregate API counts with FactTicket and runs DQ checks.

    .DESCRIPTION
        For each of the last six full months and each ticket table (incident,
        sc_req_item), compares opened and resolved Aggregate counts to
        FactTicket.csv. Differences over 1% are FAIL. Also runs FactTicket
        data-quality checks. Writes data/curated/Reconciliation.csv and returns
        a summary object with Results and HasFailures.

    .PARAMETER ConfigRoot
        Optional config folder.

    .PARAMETER DataRoot
        Optional data root override.

    .PARAMETER Settings
        Optional settings object (tests).

    .PARAMETER Credential
        Optional Basic-auth credential (tests / AuthMode=Basic).

    .PARAMETER Session
        Optional browser session (cookie auth). When omitted and AuthMode=Browser,
        Chrome opens for interactive login.

    .PARAMETER MonthCount
        Number of full months (default 6).

    .PARAMETER MaxDiffPercent
        Aggregate vs Fact failure threshold (default 1).

    .PARAMETER AsOfUtc
        Reference time for month windows (tests).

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
        [datetime]$AsOfUtc = [datetime]::UtcNow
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

    $auth = Resolve-SnAuth -Settings $Settings -ConfigRoot $ConfigRoot -Session $Session -Credential $Credential
    $Session = $auth.Session
    $Credential = $auth.Credential

    try {
    $dataRootResolved = Resolve-SnDataRoot -Settings $Settings -DataRoot $DataRoot
    $curatedDir = Join-Path $dataRootResolved 'curated'
    $stateDir = Join-Path $dataRootResolved 'state'
    $factPath = Join-Path $curatedDir 'FactTicket.csv'
    $dimAgentPath = Join-Path $curatedDir 'DimAgent.csv'
    $outPath = Join-Path $curatedDir 'Reconciliation.csv'

    if (-not (Test-Path -LiteralPath $factPath)) {
        throw "FactTicket.csv not found at '$factPath'. Run Invoke-SnTransform before reconciliation."
    }

    Write-SnLog -Level INFO -Message "Reconciliation starting; FactTicket=$factPath auth=$($auth.AuthMode)"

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
    if ($null -ne $Session) {
        $excludeParams['Session'] = $Session
    }
    if ($null -ne $Credential) {
        $excludeParams['Credential'] = $Credential
    }
    if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
        $excludeParams['ConfigRoot'] = $ConfigRoot
    }
    $excluded = Get-SnExcludedCompanies @excludeParams
    $bsiClause = [string]$excluded.Clause

    $months = @(Get-SnReconciliationMonths -MonthCount $MonthCount -AsOfUtc $AsOfUtc)
    $tableMap = @(
        [pscustomobject]@{ Table = 'incident'; TicketType = 'Incident' }
        [pscustomobject]@{ Table = 'sc_req_item'; TicketType = 'Request' }
    )
    $metrics = @('Opened', 'Resolved')

    $results = [System.Collections.Generic.List[object]]::new()

    foreach ($month in $months) {
        foreach ($tm in $tableMap) {
            foreach ($metric in $metrics) {
                $query = New-SnReconciliationQuery `
                    -Table $tm.Table `
                    -Metric $metric `
                    -ServiceOfferingName ([string]$Settings.ServiceOfferingName) `
                    -MonthStartDate $month.StartDate `
                    -MonthEndExclusiveDate $month.EndDateExclusive `
                    -BsiClause $bsiClause

                Write-SnLog -Level INFO -Message ("Aggregate {0} {1} {2}" -f $month.MonthKey, $tm.Table, $metric)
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
        Results      = $results.ToArray()
        Path         = $outPath
        FailCount    = $failCount
        PassCount    = $passCount
        InfoCount    = $infoCount
        HasFailures  = ($failCount -gt 0)
        DataRoot     = $dataRootResolved
    }
    }
    finally {
        if ($null -ne $auth -and $auth.OwnsSession -and $null -ne $auth.Session) {
            Disconnect-SnBrowserSession -Session $auth.Session
        }
    }
}
