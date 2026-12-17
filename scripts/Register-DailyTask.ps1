#Requires -Version 7.4
<#
.SYNOPSIS
    Registers or removes the Windows Task Scheduler job for the daily pipeline.
.DESCRIPTION
    Phase 0 stub. Phase 7 will register "ServiceDesk Metrics Daily" at 06:00
    Monday–Friday running pwsh Invoke-DailyRun.ps1 as the current user.
.PARAMETER Unregister
    Removes the scheduled task instead of creating it.
.NOTES
    See docs/BRIEF.md Phase 7.
#>
[CmdletBinding()]
param(
    [switch]$Unregister
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Write-Warning 'Register-DailyTask.ps1 is a Phase 0 stub. Implement in Phase 7 (see docs/BRIEF.md).'
exit 1
