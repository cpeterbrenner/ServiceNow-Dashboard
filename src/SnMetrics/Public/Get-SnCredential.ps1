#Requires -Version 7.4
function Get-SnCredential {
    <#
    .SYNOPSIS
        Reads the ServiceNow credential from Windows Credential Manager.

    .DESCRIPTION
        Looks up the credential stored under CredentialTarget from settings (or -Target).
        If missing, prompts with Get-Credential and offers to save via TUN.CredentialManager.
        Never writes or logs the password.

    .PARAMETER Target
        Credential Manager target name. Defaults to settings.CredentialTarget.

    .PARAMETER ConfigRoot
        Optional config folder for resolving CredentialTarget when -Target is omitted.

    .PARAMETER Credential
        Optional credential to return without reading Credential Manager (for tests).

    .EXAMPLE
        Get-SnCredential

        Returns the stored ServiceNow credential, prompting if needed.
    #>
    [CmdletBinding()]
    [OutputType([pscredential])]
    param(
        [Parameter()]
        [string]$Target,

        [Parameter()]
        [string]$ConfigRoot,

        [Parameter()]
        [pscredential]$Credential
    )

    if ($PSBoundParameters.ContainsKey('Credential') -and $null -ne $Credential) {
        return $Credential
    }

    if ([string]::IsNullOrWhiteSpace($Target)) {
        $configParams = @{}
        if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
            $configParams['ConfigRoot'] = $ConfigRoot
        }
        $config = Get-SnConfig @configParams
        $Target = [string]$config.Settings.CredentialTarget
    }

    if ([string]::IsNullOrWhiteSpace($Target)) {
        throw 'CredentialTarget is empty. Set CredentialTarget in settings.json or pass -Target.'
    }

    Initialize-SnCredentialManager

    $stored = $null
    try {
        $stored = Get-StoredCredential -Target $Target -ErrorAction Stop
    }
    catch {
        $stored = $null
    }

    if ($stored -is [pscredential]) {
        Write-SnLog -Level DEBUG -Message "Loaded stored credential for target '$Target' (user=$($stored.UserName))."
        return $stored
    }

    if ($null -ne $stored -and $stored.PSObject.Properties['UserName'] -and $stored.PSObject.Properties['Password']) {
        # Some module versions return a credential object rather than PSCredential.
        $secure = $stored.Password
        if ($secure -isnot [securestring]) {
            $secure = ConvertTo-SecureString -String ([string]$stored.Password) -AsPlainText -Force
        }
        $cred = [pscredential]::new([string]$stored.UserName, $secure)
        Write-SnLog -Level DEBUG -Message "Loaded stored credential for target '$Target' (user=$($cred.UserName))."
        return $cred
    }

    Write-SnLog -Level INFO -Message "No stored credential for target '$Target'; prompting."
    $prompted = Get-Credential -Message "ServiceNow credentials for target '$Target'"
    if ($null -eq $prompted) {
        throw "No credential provided for target '$Target'."
    }

    $answer = Read-Host "Save this credential to Windows Credential Manager as '$Target'? [Y/N]"
    if ($answer -match '^(y|yes)$') {
        Set-SnCredentialInternal -Target $Target -Credential $prompted
        Write-SnLog -Level INFO -Message "Saved credential for user '$($prompted.UserName)' to target '$Target'."
    }
    else {
        Write-SnLog -Level INFO -Message 'Credential not saved; using in-memory credential for this session only.'
    }

    return $prompted
}

function Set-SnCredential {
    <#
    .SYNOPSIS
        Prompts for ServiceNow credentials and stores them in Windows Credential Manager.

    .DESCRIPTION
        Uses Get-Credential and TUN.CredentialManager (installs for CurrentUser if needed)
        to save under CredentialTarget from settings, or -Target. Never logs the password.

    .PARAMETER Target
        Credential Manager target name. Defaults to settings.CredentialTarget.

    .PARAMETER ConfigRoot
        Optional config folder when resolving CredentialTarget.

    .PARAMETER Credential
        Optional credential to store without prompting.

    .EXAMPLE
        Set-SnCredential
    #>
    [CmdletBinding()]
    [OutputType([pscredential])]
    param(
        [Parameter()]
        [string]$Target,

        [Parameter()]
        [string]$ConfigRoot,

        [Parameter()]
        [pscredential]$Credential
    )

    if ([string]::IsNullOrWhiteSpace($Target)) {
        $configParams = @{}
        if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
            $configParams['ConfigRoot'] = $ConfigRoot
        }
        $config = Get-SnConfig @configParams
        $Target = [string]$config.Settings.CredentialTarget
    }

    if ([string]::IsNullOrWhiteSpace($Target)) {
        throw 'CredentialTarget is empty. Set CredentialTarget in settings.json or pass -Target.'
    }

    if (-not $PSBoundParameters.ContainsKey('Credential') -or $null -eq $Credential) {
        $Credential = Get-Credential -Message "Enter ServiceNow credentials to store as '$Target'"
    }

    if ($null -eq $Credential) {
        throw 'No credential provided; nothing was stored.'
    }

    Set-SnCredentialInternal -Target $Target -Credential $Credential
    Write-SnLog -Level INFO -Message "Stored credential for user '$($Credential.UserName)' as target '$Target'."
    return $Credential
}

function Set-SnCredentialInternal {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Target,

        [Parameter(Mandatory)]
        [pscredential]$Credential
    )

    Initialize-SnCredentialManager

    # Replace any existing target quietly so re-runs succeed.
    try {
        Remove-StoredCredential -Target $Target -ErrorAction SilentlyContinue | Out-Null
    }
    catch {
        # Ignore missing target.
    }

    $null = New-StoredCredential -Target $Target -Credentials $Credential -Persist LocalMachine
}
