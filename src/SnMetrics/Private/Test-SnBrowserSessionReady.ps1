#Requires -Version 7.4
function Test-SnLoginPageUrl {
    <#
    .SYNOPSIS
        Returns true when a browser URL still looks like a ServiceNow / SSO login page.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter()]
        [string]$Url
    )

    if ([string]::IsNullOrWhiteSpace($Url)) {
        return $true
    }

    $lower = $Url.ToLowerInvariant()
    $loginMarkers = @(
        'login.do'
        'login.jsp'
        'oauth_login'
        'external_login'
        'saml_login'
        'saml_sso'
        'side_door.do'
        'logout.do'
    )

    foreach ($marker in $loginMarkers) {
        if ($lower.Contains($marker)) {
            return $true
        }
    }

    return $false
}

function Test-SnSessionCookieSet {
    <#
    .SYNOPSIS
        Returns true when cookie names indicate an authenticated ServiceNow session.
    .DESCRIPTION
        Inspects cookie names only — never logs or returns cookie values.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter()]
        [object[]]$Cookies
    )

    if ($null -eq $Cookies -or $Cookies.Count -eq 0) {
        return $false
    }

    $sessionNames = @(
        'jsessionid'
        'glide_session_store'
        'glide_user_route'
        'glide_user'
        'sn_session'
        'bistate'
    )

    foreach ($cookie in $Cookies) {
        $name = $null
        if ($cookie -is [hashtable] -or $cookie -is [System.Collections.IDictionary]) {
            $name = [string]$cookie['name']
        }
        elseif ($null -ne $cookie.PSObject.Properties['name']) {
            $name = [string]$cookie.name
        }

        if ([string]::IsNullOrWhiteSpace($name)) {
            continue
        }

        $lower = $name.ToLowerInvariant()
        foreach ($sessionName in $sessionNames) {
            if ($lower -eq $sessionName -or $lower.StartsWith('bigipserver')) {
                return $true
            }
        }
    }

    return $false
}

function Format-SnCookieHeader {
    <#
    .SYNOPSIS
        Builds a Cookie request header from CDP cookie objects (name=value pairs).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [object[]]$Cookies
    )

    $parts = [System.Collections.Generic.List[string]]::new()
    foreach ($cookie in $Cookies) {
        $name = $null
        $value = $null
        if ($cookie -is [hashtable] -or $cookie -is [System.Collections.IDictionary]) {
            $name = [string]$cookie['name']
            $value = [string]$cookie['value']
        }
        else {
            $name = [string]$cookie.name
            $value = [string]$cookie.value
        }

        if ([string]::IsNullOrWhiteSpace($name)) {
            continue
        }

        $parts.Add("$name=$value")
    }

    return ($parts -join '; ')
}

function Select-SnCookiesForInstance {
    <#
    .SYNOPSIS
        Filters CDP cookies to those scoped to the ServiceNow instance host.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [string]$InstanceUrl,

        [Parameter()]
        [object[]]$Cookies
    )

    if ($null -eq $Cookies -or $Cookies.Count -eq 0) {
        return @()
    }

    $instanceHost = ([Uri]$InstanceUrl).Host.ToLowerInvariant()
    $matched = [System.Collections.Generic.List[object]]::new()
    foreach ($cookie in $Cookies) {
        $domain = $null
        if ($cookie -is [hashtable] -or $cookie -is [System.Collections.IDictionary]) {
            $domain = [string]$cookie['domain']
        }
        elseif ($null -ne $cookie.PSObject.Properties['domain']) {
            $domain = [string]$cookie.domain
        }

        if ([string]::IsNullOrWhiteSpace($domain)) {
            continue
        }

        $normalized = $domain.TrimStart('.').ToLowerInvariant()
        if ($normalized -eq $instanceHost -or $instanceHost.EndsWith(".$normalized") -or $normalized.EndsWith(".$instanceHost") -or $instanceHost.EndsWith($normalized)) {
            $matched.Add($cookie)
        }
    }

    return @($matched)
}

function Test-SnBrowserApiWithCookies {
    <#
    .SYNOPSIS
        Probes Table API with a Cookie header; returns true on HTTP 200.
    .DESCRIPTION
        Used as a readiness fallback when cookie names differ under SSO. Never logs cookies.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$InstanceUrl,

        [Parameter(Mandatory)]
        [string]$CookieHeader,

        [Parameter()]
        [string]$UserToken
    )

    if ([string]::IsNullOrWhiteSpace($CookieHeader)) {
        return $false
    }

    $uri = "$($InstanceUrl.TrimEnd('/'))/api/now/table/sys_user?sysparm_limit=1&sysparm_fields=sys_id&sysparm_display_value=false"
    try {
        $headers = @{
            Accept = 'application/json'
            Cookie = $CookieHeader
        }
        if (-not [string]::IsNullOrWhiteSpace($UserToken)) {
            $headers['X-UserToken'] = $UserToken
        }
        $statusCode = 0
        $null = Invoke-RestMethod -Uri $uri -Method GET -Headers $headers -TimeoutSec 20 -StatusCodeVariable statusCode -SkipHttpErrorCheck
        return ([int]$statusCode -eq 200)
    }
    catch {
        return $false
    }
}

function Test-SnBrowserSessionReady {
    <#
    .SYNOPSIS
        Determines whether Chrome shows a post-login ServiceNow session for the instance.
    .DESCRIPTION
        Ready when the active page is on the instance host and not a login URL, and either
        known session cookie names are present or a Table API probe with instance cookies
        returns HTTP 200. Cookie values are never logged.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$InstanceUrl,

        [Parameter()]
        [string]$PageUrl,

        [Parameter()]
        [object[]]$Cookies,

        [Parameter()]
        [switch]$AllowApiProbe
    )

    $instanceHost = ([Uri]$InstanceUrl).Host
    if ([string]::IsNullOrWhiteSpace($PageUrl)) {
        return $false
    }

    try {
        $pageUri = [Uri]$PageUrl
    }
    catch {
        return $false
    }

    if (-not [string]::Equals($pageUri.Host, $instanceHost, [StringComparison]::OrdinalIgnoreCase)) {
        # Allow related SSO hosts during login; not ready until back on the instance.
        return $false
    }

    if (Test-SnLoginPageUrl -Url $PageUrl) {
        return $false
    }

    # Known session cookie names are enough (domain optional on CDP payloads in tests).
    if (Test-SnSessionCookieSet -Cookies $Cookies) {
        return $true
    }

    if ($AllowApiProbe) {
        $instanceCookies = @(Select-SnCookiesForInstance -InstanceUrl $InstanceUrl -Cookies $Cookies)
        if ($instanceCookies.Count -eq 0) {
            $instanceCookies = @($Cookies)
        }
        if ($instanceCookies.Count -gt 0) {
            $header = Format-SnCookieHeader -Cookies $instanceCookies
            return (Test-SnBrowserApiWithCookies -InstanceUrl $InstanceUrl -CookieHeader $header)
        }
    }

    return $false
}
