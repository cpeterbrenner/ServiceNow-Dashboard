#Requires -Version 7.4
function Invoke-SnRequest {
    <#
    .SYNOPSIS
        Private ServiceNow REST helper with Basic auth, retries, and rate-limit handling.
    .DESCRIPTION
        Calls Invoke-RestMethod against a ServiceNow URL. Retries on 429 (Retry-After)
        and on 500/502/503/504 or timeouts with exponential backoff and jitter. Does not
        retry 401/403. Never logs credentials or Authorization headers.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Uri,

        [Parameter(Mandatory)]
        [pscredential]$Credential,

        [Parameter(Mandatory)]
        [ValidateRange(1, 3600)]
        [int]$TimeoutSec,

        [Parameter(Mandatory)]
        [ValidateRange(0, 100)]
        [int]$MaxRetries,

        [Parameter()]
        [ValidateSet('GET', 'POST', 'PUT', 'PATCH', 'DELETE')]
        [string]$Method = 'GET',

        [Parameter()]
        [object]$Body,

        [Parameter()]
        [switch]$ReturnErrorResponse
    )

    $userName = $Credential.UserName
    $password = $Credential.GetNetworkCredential().Password
    $token = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("${userName}:${password}"))
    # Clear plain password from local variable as soon as the token is built.
    $password = $null

    $headers = @{
        Authorization = "Basic $token"
        Accept        = 'application/json'
    }

    $attempt = 0
    $transientDelays = @(2, 4, 8, 16, 32)

    while ($true) {
        $attempt++
        $responseHeaders = $null
        $statusCode = 0

        try {
            $irmParams = @{
                Uri                     = $Uri
                Method                  = $Method
                Headers                 = $headers
                TimeoutSec              = $TimeoutSec
                ResponseHeadersVariable = 'responseHeaders'
                StatusCodeVariable      = 'statusCode'
                SkipHttpErrorCheck      = $true
            }
            if ($PSBoundParameters.ContainsKey('Body') -and $null -ne $Body) {
                $irmParams['Body'] = $Body
                $irmParams['ContentType'] = 'application/json'
            }

            $responseBody = Invoke-RestMethod @irmParams

            # Pester mocks of Invoke-RestMethod cannot populate *Variable parameters.
            # Module-scoped mocks set SnIrmTest*; real IRM always sets statusCode.
            if ([int]$statusCode -eq 0 -and $null -ne $script:SnIrmTestStatusCode) {
                $statusCode = [int]$script:SnIrmTestStatusCode
                $responseHeaders = $script:SnIrmTestHeaders
            }
            $script:SnIrmTestStatusCode = $null
            $script:SnIrmTestHeaders = $null
        }
        catch {
            $script:SnIrmTestStatusCode = $null
            $script:SnIrmTestHeaders = $null

            # Timeouts and transport failures (no HTTP status).
            $isTimeout = $_.Exception -is [System.Threading.Tasks.TaskCanceledException] -or
                $_.Exception.InnerException -is [System.Threading.Tasks.TaskCanceledException] -or
                ($_.Exception.Message -match 'timeout|timed out|TaskCanceled')

            if (-not $isTimeout) {
                throw
            }

            if ($attempt -gt $MaxRetries) {
                Write-SnLog -Level ERROR -Message "Request timed out after $MaxRetries retries: $Uri"
                throw "ServiceNow request timed out after $MaxRetries retries: $Uri"
            }

            $delay = Get-SnRetryDelaySeconds -Attempt $attempt -DelaySeconds $transientDelays
            Write-SnLog -Level WARN -Message "Timeout on attempt $attempt for $Uri; waiting $([math]::Round($delay, 2))s before retry."
            Start-Sleep -Seconds $delay
            continue
        }

        $statusInt = [int]$statusCode
        $headerMap = ConvertTo-SnHeaderMap -Headers $responseHeaders

        if ($statusInt -eq 200) {
            return [pscustomobject]@{
                Body       = $responseBody
                Headers    = $headerMap
                StatusCode = $statusInt
            }
        }

        if ($statusInt -eq 401 -or $statusInt -eq 403) {
            Write-SnLog -Level ERROR -Message "ServiceNow returned HTTP $statusInt (no retry). Check credentials and roles."
            if ($ReturnErrorResponse) {
                return [pscustomobject]@{
                    Body       = $responseBody
                    Headers    = $headerMap
                    StatusCode = $statusInt
                }
            }
            throw @"
ServiceNow authentication/authorization failed (HTTP $statusInt).
Run scripts/Set-SnCredential.ps1 to update your stored credential, or verify your account has the roles needed for Table API access.
"@
        }

        if ($statusInt -eq 429) {
            if ($attempt -gt $MaxRetries) {
                Write-SnLog -Level ERROR -Message "Rate limited (429) after $MaxRetries retries: $Uri"
                throw "ServiceNow rate limit (HTTP 429) exceeded MaxRetries ($MaxRetries): $Uri"
            }

            $retryAfter = 60
            if ($headerMap.ContainsKey('Retry-After') -and -not [string]::IsNullOrWhiteSpace($headerMap['Retry-After'])) {
                $rawRetry = $headerMap['Retry-After']
                if ($rawRetry -match '^\d+$') {
                    $retryAfter = [int]$rawRetry
                }
                else {
                    try {
                        $until = [DateTimeOffset]::Parse($rawRetry, [Globalization.CultureInfo]::InvariantCulture)
                        $retryAfter = [Math]::Max(1, [int]($until - [DateTimeOffset]::UtcNow).TotalSeconds)
                    }
                    catch {
                        $retryAfter = 60
                    }
                }
            }

            $rule = $null
            if ($headerMap.ContainsKey('X-RateLimit-Rule')) {
                $rule = $headerMap['X-RateLimit-Rule']
            }
            elseif ($headerMap.ContainsKey('x-ratelimit-rule')) {
                $rule = $headerMap['x-ratelimit-rule']
            }

            if ($rule) {
                Write-SnLog -Level WARN -Message "HTTP 429 rate limited (X-RateLimit-Rule=$rule); waiting ${retryAfter}s (attempt $attempt)."
            }
            else {
                Write-SnLog -Level WARN -Message "HTTP 429 rate limited; waiting ${retryAfter}s (attempt $attempt)."
            }

            Start-Sleep -Seconds $retryAfter
            continue
        }

        if ($statusInt -in 500, 502, 503, 504) {
            if ($attempt -gt $MaxRetries) {
                Write-SnLog -Level ERROR -Message "HTTP $statusInt after $MaxRetries retries: $Uri"
                throw "ServiceNow server error (HTTP $statusInt) after $MaxRetries retries: $Uri"
            }

            $delay = Get-SnRetryDelaySeconds -Attempt $attempt -DelaySeconds $transientDelays
            Write-SnLog -Level WARN -Message "HTTP $statusInt on attempt $attempt; waiting $([math]::Round($delay, 2))s before retry."
            Start-Sleep -Seconds $delay
            continue
        }

        if ($ReturnErrorResponse) {
            return [pscustomobject]@{
                Body       = $responseBody
                Headers    = $headerMap
                StatusCode = $statusInt
            }
        }

        Write-SnLog -Level ERROR -Message "Unexpected HTTP $statusInt from ServiceNow: $Uri"
        throw "Unexpected ServiceNow HTTP status $statusInt for $Uri"
    }
}

function ConvertTo-SnHeaderMap {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter()]
        [object]$Headers
    )

    $map = @{}
    if ($null -eq $Headers) {
        return $map
    }

    if ($Headers -is [System.Net.Http.Headers.HttpResponseHeaders]) {
        foreach ($key in $Headers.Keys()) {
            $values = $Headers.GetValues($key)
            $map[$key] = ($values -join ', ')
        }
        return $map
    }

    foreach ($key in @($Headers.Keys)) {
        $value = $Headers[$key]
        if ($value -is [System.Array]) {
            $map["$key"] = ($value -join ', ')
        }
        else {
            $map["$key"] = [string]$value
        }
    }

    return $map
}

function Get-SnRetryDelaySeconds {
    [CmdletBinding()]
    [OutputType([double])]
    param(
        [Parameter(Mandatory)]
        [int]$Attempt,

        [Parameter(Mandatory)]
        [int[]]$DelaySeconds
    )

    $index = [Math]::Min($Attempt, $DelaySeconds.Count) - 1
    if ($index -lt 0) {
        $index = 0
    }

    $base = [double]$DelaySeconds[$index]
    $jitterMax = [Math]::Max(0.1, $base * 0.25)
    $jitter = Get-Random -Minimum 0.0 -Maximum $jitterMax
    return $base + $jitter
}

function Get-SnHeaderValue {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [hashtable]$Headers,

        [Parameter(Mandatory)]
        [string]$Name
    )

    foreach ($key in $Headers.Keys) {
        if ([string]::Equals($key, $Name, [StringComparison]::OrdinalIgnoreCase)) {
            return [string]$Headers[$key]
        }
    }

    return $null
}

function Test-SnLinkRelNext {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter()]
        [string]$LinkHeader
    )

    if ([string]::IsNullOrWhiteSpace($LinkHeader)) {
        return $false
    }

    return [bool]($LinkHeader -match '(?i)rel\s*=\s*"?next"?')
}
