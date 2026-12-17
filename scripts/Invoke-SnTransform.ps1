#Requires -Version 7.4
<#
.SYNOPSIS
    Transforms raw ServiceNow CSV into curated fact and dimension tables.
.DESCRIPTION
    Applies scope rules, business-hours durations, FCR and target flags, and writes
    data/curated/*.csv plus docs/validation-sample.csv. Exit 0 on success, 1 on failure.
.PARAMETER ConfigRoot
    Optional path to the config folder.
.PARAMETER DataRoot
    Optional data root override.
.NOTES
    See docs/BRIEF.md Phase 4. No credentials are used in transform.
#>
[CmdletBinding()]
param(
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

$transformParams = @{}
if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
    $transformParams['ConfigRoot'] = $ConfigRoot
}
if (-not [string]::IsNullOrWhiteSpace($DataRoot)) {
    $transformParams['DataRoot'] = $DataRoot
}

try {
    $null = Invoke-SnTransform @transformParams
    exit 0
}
catch {
    Write-SnLog -Level ERROR -Message "Invoke-SnTransform.ps1 failed: $($_.Exception.Message)"
    Write-Error -Message $_.Exception.Message
    exit 1
}
