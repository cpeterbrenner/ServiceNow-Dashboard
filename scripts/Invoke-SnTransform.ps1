#Requires -Version 7.4
<#
.SYNOPSIS
    Transforms raw ServiceNow CSV into curated fact and dimension tables.
.DESCRIPTION
    Phase 0 stub. Phase 4 will apply scope rules, business-hours durations,
    FCR and target flags, and write data/curated/*.csv.
.NOTES
    See docs/BRIEF.md Phase 4. No credentials are used in transform.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Write-Warning 'Invoke-SnTransform.ps1 is a Phase 0 stub. Implement in Phase 4 (see docs/BRIEF.md).'
exit 1
