#Requires -Version 7.4
<#
.SYNOPSIS
    SnMetrics module root for the ServiceNow help desk metrics pipeline.
.DESCRIPTION
    Loads private then public function scripts. Phase 2 exports the ServiceNow REST
    client, credential helpers, access probe, and logging alongside Get-SnConfig.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Module folder (src/SnMetrics); repo root is two levels up for default config path.
$script:SnMetricsModuleRoot = $PSScriptRoot
$script:SnMetricsRepoRoot   = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

# Test seam for Pester mocks of Invoke-RestMethod (cannot populate *Variable params).
$script:SnIrmTestStatusCode = $null
$script:SnIrmTestHeaders = $null

$privatePath = Join-Path $PSScriptRoot 'Private'
$publicPath  = Join-Path $PSScriptRoot 'Public'

# Load Write-SnLog first so private helpers can call it during import-time init if needed.
$orderedPublic = @(
    'Write-SnLog.ps1'
    'Get-SnConfig.ps1'
    'Get-SnCredential.ps1'
    'Get-SnTableRecords.ps1'
    'Get-SnRecordsByIdBatch.ps1'
    'Test-SnAccess.ps1'
)

Get-ChildItem -Path $privatePath -Filter '*.ps1' -ErrorAction SilentlyContinue |
    Sort-Object Name |
    ForEach-Object { . $_.FullName }

# Dot-source Write-SnLog before other private? Initialize-SnCredentialManager needs it at runtime only.
# Ensure public load order: Write-SnLog before credential helpers.
$loaded = @{}
foreach ($name in $orderedPublic) {
    $path = Join-Path $publicPath $name
    if (Test-Path -LiteralPath $path) {
        . $path
        $loaded[$name] = $true
    }
}

Get-ChildItem -Path $publicPath -Filter '*.ps1' -ErrorAction SilentlyContinue |
    Where-Object { -not $loaded.ContainsKey($_.Name) } |
    ForEach-Object { . $_.FullName }

$exportList = @(
    'Get-SnConfig'
    'Get-SnCredential'
    'Set-SnCredential'
    'Get-SnTableRecords'
    'Get-SnRecordsByIdBatch'
    'Test-SnAccess'
    'Write-SnLog'
)
Export-ModuleMember -Function $exportList
