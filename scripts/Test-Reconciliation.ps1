#Requires -Version 7.4
<#
.SYNOPSIS
    Reconciles curated FactTicket counts against ServiceNow Aggregate API stats.
.DESCRIPTION
    Phase 0 stub. Phase 6 will compare monthly opened/resolved counts, run data
    quality checks, and write data/curated/Reconciliation.csv.
.NOTES
    See docs/BRIEF.md Phase 6.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Write-Warning 'Test-Reconciliation.ps1 is a Phase 0 stub. Implement in Phase 6 (see docs/BRIEF.md).'
exit 1
