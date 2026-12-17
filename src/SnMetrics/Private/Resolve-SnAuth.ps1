#Requires -Version 7.4
function Resolve-SnAuth {
    <#
    .SYNOPSIS
        Resolves browser session or Basic credential for ServiceNow REST calls.
    .DESCRIPTION
        Prefer an explicit -Session. Otherwise, when AuthMode is Browser (default), opens
        Chrome for interactive login. When AuthMode is Basic, uses Credential Manager via
        Get-SnCredential. Returns a context object; OwnsSession is true when this helper
        created the browser session (caller should Disconnect in finally).
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [pscustomobject]$Settings,

        [Parameter()]
        [string]$ConfigRoot,

        [Parameter()]
        [pscustomobject]$Session,

        [Parameter()]
        [pscredential]$Credential
    )

    if ($null -ne $Session) {
        return [pscustomobject]@{
            Session     = $Session
            Credential  = $null
            OwnsSession = $false
            AuthMode    = 'Browser'
        }
    }

    if ($null -ne $Credential) {
        return [pscustomobject]@{
            Session     = $null
            Credential  = $Credential
            OwnsSession = $false
            AuthMode    = 'Basic'
        }
    }

    if ($null -eq $Settings) {
        $configParams = @{}
        if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
            $configParams['ConfigRoot'] = $ConfigRoot
        }
        $config = Get-SnConfig @configParams
        $Settings = $config.Settings
        if ([string]::IsNullOrWhiteSpace($ConfigRoot)) {
            $ConfigRoot = $config.ConfigRoot
        }
    }

    $authMode = 'Browser'
    if ($null -ne $Settings.PSObject.Properties['AuthMode'] -and
        -not [string]::IsNullOrWhiteSpace([string]$Settings.AuthMode)) {
        $authMode = [string]$Settings.AuthMode
    }

    if ($authMode -eq 'Basic') {
        $credParams = @{
            Target = [string]$Settings.CredentialTarget
        }
        if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
            $credParams['ConfigRoot'] = $ConfigRoot
        }
        $cred = Get-SnCredential @credParams
        return [pscustomobject]@{
            Session     = $null
            Credential  = $cred
            OwnsSession = $false
            AuthMode    = 'Basic'
        }
    }

    if ($authMode -ne 'Browser') {
        throw "settings.AuthMode must be 'Browser' or 'Basic' (got '$authMode')."
    }

    $connectParams = @{
        Settings = $Settings
    }
    if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
        $connectParams['ConfigRoot'] = $ConfigRoot
    }
    $browserSession = Connect-SnBrowserSession @connectParams
    return [pscustomobject]@{
        Session     = $browserSession
        Credential  = $null
        OwnsSession = $true
        AuthMode    = 'Browser'
    }
}
