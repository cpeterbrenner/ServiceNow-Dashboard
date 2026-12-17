#Requires -Version 7.4
<#
.SYNOPSIS
    SnMetrics module root. Public and private functions are loaded in later phases.
.DESCRIPTION
    Phase 0 scaffold: loads any .ps1 files under Public/ and Private/ when present.
    Business rules and ServiceNow client functions are added in Phases 1–4.
#>

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# Module folder (src/SnMetrics); repo root is two levels up for default config path.
$script:SnMetricsModuleRoot = $PSScriptRoot
$script:SnMetricsRepoRoot   = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)

$privatePath = Join-Path $PSScriptRoot 'Private'
$publicPath  = Join-Path $PSScriptRoot 'Public'

Get-ChildItem -Path $privatePath -Filter '*.ps1' -ErrorAction SilentlyContinue |
    ForEach-Object { . $_.FullName }

$publicFunctions = @(
    Get-ChildItem -Path $publicPath -Filter '*.ps1' -ErrorAction SilentlyContinue
)

foreach ($functionFile in $publicFunctions) {
    . $functionFile.FullName
}

if ($publicFunctions.Count -gt 0) {
    Export-ModuleMember -Function $publicFunctions.BaseName
}
