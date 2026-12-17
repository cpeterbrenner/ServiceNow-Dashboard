#Requires -Version 7.4
<#
.SYNOPSIS
    Stores ServiceNow credentials in Windows Credential Manager.
.DESCRIPTION
    Phase 0 stub. Phase 2 will prompt with Get-Credential and save under the
    CredentialTarget from config/settings.json via TUN.CredentialManager.
    Never writes passwords to disk, logs, or the console.
.NOTES
    See docs/BRIEF.md Phase 2.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Write-Warning 'Set-SnCredential.ps1 is a Phase 0 stub. Implement in Phase 2 (see docs/BRIEF.md).'
exit 1
