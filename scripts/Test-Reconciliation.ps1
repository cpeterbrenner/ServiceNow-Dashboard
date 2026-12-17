#Requires -Version 7.4
<#
.SYNOPSIS
    Reconciles curated FactTicket counts against ServiceNow (same auth as extract).
.DESCRIPTION
    Compares opened and resolved counts for each of the last six full months
    (incident and sc_req_item) versus FactTicket.csv.
    AuthMode=Browser (default): Chrome list.do CSV counts after interactive login
    (same pattern as Invoke-SnExtract.ps1). AuthMode=Basic: Aggregate (stats) API.
    Runs FactTicket data-quality checks, writes data/curated/Reconciliation.csv,
    prints a console summary, and exits 1 when any check is FAIL.
.PARAMETER ConfigRoot
    Optional path to the config folder.
.PARAMETER DataRoot
    Optional data root override.
.PARAMETER MonthCount
    Number of full months to reconcile (default 6).
.PARAMETER MaxDiffPercent
    Maximum allowed Aggregate vs Fact difference (default 1).
.NOTES
    See docs/BRIEF.md Phase 6. Instance URL comes from config/settings.json.
#>
[CmdletBinding()]
param(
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

$reconParams = @{
    MonthCount      = $MonthCount
    MaxDiffPercent  = $MaxDiffPercent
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
        Write-Error -Message ("Reconciliation failed: {0} FAIL check(s). See {1}" -f `
                $summary.FailCount, $summary.Path)
        exit 1
    }
    exit 0
}
catch {
    Write-Error -Message $_.Exception.Message
    exit 1
}
