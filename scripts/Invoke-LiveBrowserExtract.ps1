#Requires -Version 7.4
<#
.SYNOPSIS
    Local helper: Chrome /sp login + Full list.do CSV extract (not for CI).
.NOTES
    Uses InstanceUrl override for a live instance; does not rewrite settings.json.
    Mirrors Export-ServiceNowIncidents.ps1 / Export-ServiceNowRequestedItems.ps1:
    interactive Chrome login, then list.do?CSV downloads for incident and sc_req_item.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$InstanceUrl,

    [Parameter()]
    [ValidateRange(30, 7200)]
    [int]$CsvTimeoutSec = 600
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $repoRoot
Import-Module (Join-Path $repoRoot 'src\SnMetrics\SnMetrics.psd1') -Force

$cfg = Get-SnConfig
$settings = $cfg.Settings
if (-not [string]::IsNullOrWhiteSpace($InstanceUrl)) {
    $settings.InstanceUrl = $InstanceUrl
}
$settings.AuthMode = 'Browser'
if ($null -eq $settings.PSObject.Properties['CsvDownloadTimeoutSec']) {
    $settings | Add-Member -NotePropertyName CsvDownloadTimeoutSec -NotePropertyValue $CsvTimeoutSec
}
else {
    $settings.CsvDownloadTimeoutSec = $CsvTimeoutSec
}

$resolvedUrl = ([string]$settings.InstanceUrl).TrimEnd('/')
Write-Host "List.do Chrome extract against $resolvedUrl (BRIEF service_offering filters)." -ForegroundColor Cyan
Write-Host 'Chrome will open to /sp; sign in, press Enter, then CSV downloads start.' -ForegroundColor Cyan

$dataRoot = Join-Path $repoRoot 'data'
$result = Invoke-SnExtract -Mode Full -Settings $settings -DataRoot $dataRoot
$result | Format-List
Write-Host 'LIVE_EXTRACT_OK' -ForegroundColor Green
