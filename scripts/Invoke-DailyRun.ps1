#Requires -Version 7.4
<#
.SYNOPSIS
    Runs extract, transform, and reconciliation in order for a daily pipeline.
.DESCRIPTION
    Phase 0 stub. Phase 7 will run Extract (Auto), Transform, then
    Test-Reconciliation, stopping on first failure. Optional -CopyTo for
    OneDrive/SharePoint sync folders.
.PARAMETER CopyTo
    Optional destination folder for curated data and config.
.NOTES
    See docs/BRIEF.md Phase 7.
#>
[CmdletBinding()]
param(
    [string]$CopyTo
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Write-Warning 'Invoke-DailyRun.ps1 is a Phase 0 stub. Implement in Phase 7 (see docs/BRIEF.md).'
exit 1
