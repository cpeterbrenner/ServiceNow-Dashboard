#Requires -Version 7.4
<#
.SYNOPSIS
    Extracts in-scope ServiceNow tables to data/raw.
.DESCRIPTION
    Full or incremental extract via the SnMetrics client: BSI company exclusion,
    ticket and related-row pulls, CSV merge by sys_id, HistoryMonths retention,
    watermarks, and RunLog. Exit 0 on success, 1 on failure (errors logged).
.PARAMETER Mode
    Auto (default), Full, or Incremental.
.PARAMETER ConfigRoot
    Optional path to the config folder.
.PARAMETER DataRoot
    Optional data root override.
.NOTES
    See docs/BRIEF.md Phase 3. Instance URL comes from config/settings.json.
#>
[CmdletBinding()]
param(
    [ValidateSet('Auto', 'Full', 'Incremental')]
    [string]$Mode = 'Auto',

    [Parameter()]
    [string]$ConfigRoot,

    [Parameter()]
    [string]$DataRoot
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$moduleManifest = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
Import-Module $moduleManifest -Force

$extractParams = @{
    Mode = $Mode
}
if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
    $extractParams['ConfigRoot'] = $ConfigRoot
}
if (-not [string]::IsNullOrWhiteSpace($DataRoot)) {
    $extractParams['DataRoot'] = $DataRoot
}

try {
    $null = Invoke-SnExtract @extractParams
    exit 0
}
catch {
    # Invoke-SnExtract already logged the error and wrote a Failed RunLog row when possible.
    Write-Error -Message $_.Exception.Message
    exit 1
}
