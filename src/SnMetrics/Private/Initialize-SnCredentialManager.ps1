#Requires -Version 7.4
function Initialize-SnCredentialManager {
    <#
    .SYNOPSIS
        Ensures TUN.CredentialManager is installed and imported.
    .DESCRIPTION
        Installs TUN.CredentialManager for CurrentUser when missing, then imports it.
        Windows Credential Manager access requires this module (Phase 2).
    #>
    [CmdletBinding()]
    param()

    $available = Get-Module -Name TUN.CredentialManager -ListAvailable -ErrorAction SilentlyContinue
    if (-not $available) {
        Write-SnLog -Level INFO -Message 'TUN.CredentialManager not found; installing for CurrentUser.'
        Install-Module -Name TUN.CredentialManager -Scope CurrentUser -Force -AllowClobber -ErrorAction Stop
    }

    Import-Module -Name TUN.CredentialManager -ErrorAction Stop
}
