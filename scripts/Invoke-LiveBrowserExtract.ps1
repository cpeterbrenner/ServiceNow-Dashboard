#Requires -Version 7.4
<#
.SYNOPSIS
    Local helper: browser login + Test-SnAccess + Full extract (not for CI).
.NOTES
    Uses InstanceUrl override for live assaabloy instance; does not rewrite settings.json.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$InstanceUrl,

    [Parameter()]
    [ValidateRange(30, 3600)]
    [int]$LoginTimeoutSec = 300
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
$settings.BrowserLoginTimeoutSec = $LoginTimeoutSec
$resolvedUrl = ([string]$settings.InstanceUrl).TrimEnd('/')

Write-Host "Opening Chrome for ServiceNow login ($resolvedUrl). Complete SSO in the browser window..." -ForegroundColor Cyan
$session = Connect-SnBrowserSession -Settings $settings -TimeoutSec $LoginTimeoutSec
Write-Host ("Session ready. Cookie names: {0}" -f ($session.CookieNames -join ', ')) -ForegroundColor Green

try {
    Write-Host 'Running Test-SnAccess...' -ForegroundColor Cyan
    $dataRoot = Join-Path $repoRoot 'data'
    $access = Test-SnAccess -Settings $settings -Session $session -DataRoot $dataRoot
    $access | Format-Table Table, Readable, StatusCode -AutoSize
    $readable = @($access | Where-Object { $_.Readable }).Count
    Write-Host "Readable tables: $readable / $($access.Count)"
    if ($readable -lt 1) {
        throw 'No tables readable after browser login.'
    }

    Write-Host 'Starting Full extract (this may take a while)...' -ForegroundColor Cyan
    $result = Invoke-SnExtract -Mode Full -Settings $settings -Session $session -DataRoot $dataRoot
    $result | Format-List
    Write-Host 'LIVE_EXTRACT_OK' -ForegroundColor Green
}
finally {
    Disconnect-SnBrowserSession -Session $session
}
