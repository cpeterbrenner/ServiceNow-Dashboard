#Requires -Version 7.4
<#
.SYNOPSIS
    Stores ServiceNow credentials in Windows Credential Manager (optional Basic auth).
.DESCRIPTION
    Prompts with Get-Credential and saves under CredentialTarget from
    config/settings.json via TUN.CredentialManager (installs for CurrentUser if missing).
    Never writes passwords to disk, logs, or the console.

    Default extract auth is AuthMode=Browser (Chrome interactive login). This script is
    only needed when settings.AuthMode is set to Basic (username/password REST).
.NOTES
    See docs/BRIEF.md Phase 2; browser SSO is preferred when Basic auth returns 401.
#>
[CmdletBinding()]
param(
    [Parameter()]
    [string]$ConfigRoot,

    [Parameter()]
    [string]$Target
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$moduleManifest = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
Import-Module $moduleManifest -Force

$setParams = @{}
if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
    $setParams['ConfigRoot'] = $ConfigRoot
}
if (-not [string]::IsNullOrWhiteSpace($Target)) {
    $setParams['Target'] = $Target
}

$cred = Set-SnCredential @setParams
Write-Host "Credential stored for user '$($cred.UserName)'." -ForegroundColor Green
exit 0
