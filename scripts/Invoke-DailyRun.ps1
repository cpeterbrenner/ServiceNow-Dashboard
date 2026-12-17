#Requires -Version 7.4
<#
.SYNOPSIS
    Runs extract, transform, and reconciliation in order for a daily pipeline.
.DESCRIPTION
    Executes Invoke-SnExtract (Mode Auto), Invoke-SnTransform, then
    Invoke-SnReconciliation. Stops at the first failure (non-zero exit semantics).
    Writes one summary line to the daily run log. Optional -CopyTo copies
    data/curated and config to a synced OneDrive or SharePoint folder for
    Power BI service refresh.
.PARAMETER CopyTo
    Optional destination folder. When set, copies curated CSV output and the
    config folder into that path after a successful pipeline run.
.PARAMETER ConfigRoot
    Optional path to the config folder.
.PARAMETER DataRoot
    Optional data root override.
.PARAMETER MonthCount
    Number of full months to reconcile (default 6). Passed to reconciliation.
.PARAMETER MaxDiffPercent
    Maximum Aggregate vs Fact difference percent (default 1).
.NOTES
    See docs/BRIEF.md Phase 7. Never logs credentials.
.EXAMPLE
    ./scripts/Invoke-DailyRun.ps1
.EXAMPLE
    ./scripts/Invoke-DailyRun.ps1 -CopyTo "$env:OneDrive\ServiceDeskMetrics"
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$CopyTo,

    [Parameter()]
    [string]$ConfigRoot,

    [Parameter()]
    [string]$DataRoot,

    [Parameter()]
    [ValidateRange(1, 24)]
    [int]$MonthCount = 6,

    [Parameter()]
    [ValidateRange(0, 100)]
    [double]$MaxDiffPercent = 1.0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$moduleManifest = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
Import-Module $moduleManifest -Force

$startedAt = Get-Date
$failedStep = $null
$status = 'Success'

function Get-SnDailyDataRoot {
    [CmdletBinding()]
    param(
        [string]$Override,
        [string]$ConfigPath
    )

    if (-not [string]::IsNullOrWhiteSpace($Override)) {
        return [System.IO.Path]::GetFullPath($Override)
    }

    $cfg = Get-SnConfig -ConfigRoot $ConfigPath
    $dataRootSetting = [string]$cfg.Settings.DataRoot
    if ([System.IO.Path]::IsPathRooted($dataRootSetting)) {
        return [System.IO.Path]::GetFullPath($dataRootSetting)
    }
    return [System.IO.Path]::GetFullPath((Join-Path $repoRoot $dataRootSetting))
}

function Copy-SnDailyOutputs {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Destination,

        [Parameter(Mandatory)]
        [string]$CuratedPath,

        [Parameter(Mandatory)]
        [string]$ConfigPath
    )

    if (-not (Test-Path -LiteralPath $Destination)) {
        New-Item -ItemType Directory -Path $Destination -Force | Out-Null
    }

    $destCurated = Join-Path $Destination 'curated'
    $destConfig = Join-Path $Destination 'config'

    if (-not (Test-Path -LiteralPath $CuratedPath)) {
        throw "Curated folder not found: $CuratedPath"
    }
    if (-not (Test-Path -LiteralPath $ConfigPath)) {
        throw "Config folder not found: $ConfigPath"
    }

    if (Test-Path -LiteralPath $destCurated) {
        Remove-Item -LiteralPath $destCurated -Recurse -Force
    }
    if (Test-Path -LiteralPath $destConfig) {
        Remove-Item -LiteralPath $destConfig -Recurse -Force
    }

    Copy-Item -LiteralPath $CuratedPath -Destination $destCurated -Recurse -Force
    Copy-Item -LiteralPath $ConfigPath -Destination $destConfig -Recurse -Force
}

try {
    Write-SnLog -Level INFO -Message 'DailyRun started (Extract Auto → Transform → Reconciliation).'

    # --- Step 1: Extract ---
    $extractParams = @{ Mode = 'Auto' }
    if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
        $extractParams['ConfigRoot'] = $ConfigRoot
    }
    if (-not [string]::IsNullOrWhiteSpace($DataRoot)) {
        $extractParams['DataRoot'] = $DataRoot
    }

    try {
        $null = Invoke-SnExtract @extractParams
    }
    catch {
        $failedStep = 'Extract'
        throw
    }

    # --- Step 2: Transform ---
    $transformParams = @{}
    if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
        $transformParams['ConfigRoot'] = $ConfigRoot
    }
    if (-not [string]::IsNullOrWhiteSpace($DataRoot)) {
        $transformParams['DataRoot'] = $DataRoot
    }

    try {
        $null = Invoke-SnTransform @transformParams
    }
    catch {
        $failedStep = 'Transform'
        throw
    }

    # --- Step 3: Reconciliation ---
    $reconParams = @{
        MonthCount     = $MonthCount
        MaxDiffPercent = $MaxDiffPercent
    }
    if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
        $reconParams['ConfigRoot'] = $ConfigRoot
    }
    if (-not [string]::IsNullOrWhiteSpace($DataRoot)) {
        $reconParams['DataRoot'] = $DataRoot
    }

    try {
        $summary = Invoke-SnReconciliation @reconParams
        if ($summary.HasFailures) {
            $failedStep = 'Reconciliation'
            throw ("Reconciliation failed: {0} FAIL check(s). See {1}" -f `
                    $summary.FailCount, $summary.Path)
        }
    }
    catch {
        if (-not $failedStep) {
            $failedStep = 'Reconciliation'
        }
        throw
    }

    # --- Optional copy ---
    if (-not [string]::IsNullOrWhiteSpace($CopyTo)) {
        try {
            $resolvedConfig = if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
                [System.IO.Path]::GetFullPath($ConfigRoot)
            }
            else {
                Join-Path $repoRoot 'config'
            }
            $resolvedData = Get-SnDailyDataRoot -Override $DataRoot -ConfigPath $resolvedConfig
            $curatedPath = Join-Path $resolvedData 'curated'
            Copy-SnDailyOutputs -Destination $CopyTo -CuratedPath $curatedPath -ConfigPath $resolvedConfig
            Write-SnLog -Level INFO -Message "DailyRun copied curated+config to '$CopyTo'."
        }
        catch {
            $failedStep = 'CopyTo'
            throw
        }
    }
}
catch {
    $status = 'Failed'
    $script:DailyRunError = $_.Exception.Message
    if (-not $failedStep) {
        $failedStep = 'Unknown'
    }
    Write-SnLog -Level ERROR -Message "DailyRun failed at ${failedStep}: $($script:DailyRunError)"
}
finally {
    $elapsed = (Get-Date) - $startedAt
    $elapsedText = '{0:hh\:mm\:ss}' -f $elapsed
    if ($status -eq 'Success') {
        Write-SnLog -Level INFO -Message ("DailyRun summary: Status=Success FailedStep=None Elapsed={0}" -f $elapsedText)
    }
    else {
        Write-SnLog -Level INFO -Message ("DailyRun summary: Status=Failed FailedStep={0} Elapsed={1}" -f $failedStep, $elapsedText)
    }
}

if ($status -ne 'Success') {
    Write-Error -Message $script:DailyRunError
    exit 1
}

exit 0
