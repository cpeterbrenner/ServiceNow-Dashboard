#Requires -Version 7.4
<#
.SYNOPSIS
    Registers or removes the Windows Task Scheduler job for the daily pipeline.
.DESCRIPTION
    Registers task "ServiceDesk Metrics Daily" to run Monday–Friday at 06:00,
    invoking pwsh with scripts/Invoke-DailyRun.ps1 as the current user with
    "Run only when user is logged on" (Credential Manager is per-user) and a
    60-minute execution time limit. Use -Unregister to remove the task.
.PARAMETER Unregister
    Removes the scheduled task instead of creating or updating it.
.PARAMETER TaskName
    Task Scheduler display name. Default: ServiceDesk Metrics Daily.
.PARAMETER CopyTo
    Optional -CopyTo path forwarded to Invoke-DailyRun.ps1 when the task runs.
.PARAMETER At
    Daily start time. Default 06:00.
.NOTES
    Windows only. See docs/BRIEF.md Phase 7.
.EXAMPLE
    ./scripts/Register-DailyTask.ps1
.EXAMPLE
    ./scripts/Register-DailyTask.ps1 -CopyTo "$env:OneDrive\ServiceDeskMetrics"
.EXAMPLE
    ./scripts/Register-DailyTask.ps1 -Unregister
#>
[CmdletBinding()]
param(
    [Parameter()]
    [switch]$Unregister,

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$TaskName = 'ServiceDesk Metrics Daily',

    [Parameter()]
    [string]$CopyTo,

    [Parameter()]
    [datetime]$At = (Get-Date '06:00')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($IsLinux -or $IsMacOS) {
    throw 'Register-DailyTask.ps1 requires Windows Task Scheduler. Run this script on the Windows machine that hosts the daily extract.'
}

$repoRoot = Split-Path -Parent $PSScriptRoot
$dailyRunScript = Join-Path $PSScriptRoot 'Invoke-DailyRun.ps1'
if (-not (Test-Path -LiteralPath $dailyRunScript)) {
    throw "Invoke-DailyRun.ps1 not found at $dailyRunScript"
}

$existing = Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue

if ($Unregister) {
    if ($null -eq $existing) {
        Write-Host "Scheduled task '$TaskName' is not registered."
        exit 0
    }
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
    Write-Host "Unregistered scheduled task '$TaskName'."
    exit 0
}

$pwshPath = (Get-Command pwsh -ErrorAction Stop).Source
$argumentList = @(
    '-NoProfile'
    '-ExecutionPolicy'
    'Bypass'
    '-File'
    "`"$dailyRunScript`""
)
if (-not [string]::IsNullOrWhiteSpace($CopyTo)) {
    $argumentList += '-CopyTo'
    $argumentList += "`"$CopyTo`""
}
$arguments = $argumentList -join ' '

$action = New-ScheduledTaskAction -Execute $pwshPath -Argument $arguments -WorkingDirectory $repoRoot
$trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday, Tuesday, Wednesday, Thursday, Friday -At $At
# InteractiveToken = run only when the user is logged on (Credential Manager is per-user).
$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -StartWhenAvailable `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 60)

$task = New-ScheduledTask -Action $action -Trigger $trigger -Principal $principal -Settings $settings `
    -Description 'AAES ServiceNow help desk metrics: Extract (Auto) → Transform → Reconciliation. See docs/BRIEF.md Phase 7.'

if ($null -ne $existing) {
    Set-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings | Out-Null
    Write-Host "Updated scheduled task '$TaskName' (Mon–Fri at $($At.ToString('HH:mm')), 60-minute limit, logged-on only)."
}
else {
    Register-ScheduledTask -TaskName $TaskName -InputObject $task | Out-Null
    Write-Host "Registered scheduled task '$TaskName' (Mon–Fri at $($At.ToString('HH:mm')), 60-minute limit, logged-on only)."
}

exit 0
