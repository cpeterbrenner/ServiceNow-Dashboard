#Requires -Version 7.4
<#
.SYNOPSIS
    Extracts in-scope ServiceNow tables to data/raw.
.DESCRIPTION
    Phase 0 stub. Phase 3 will call the SnMetrics client for full or incremental
    extract, merge by sys_id, and advance watermarks.
.PARAMETER Mode
    Auto (default), Full, or Incremental.
.NOTES
    See docs/BRIEF.md Phase 3. Instance URL comes from config/settings.json.
#>
[CmdletBinding()]
param(
    [ValidateSet('Auto', 'Full', 'Incremental')]
    [string]$Mode = 'Auto'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Write-Warning "Invoke-SnExtract.ps1 is a Phase 0 stub (Mode=$Mode). Implement in Phase 3 (see docs/BRIEF.md)."
exit 1
