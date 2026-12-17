#Requires -Version 7.4
function Get-SnAggregateCount {
    <#
    .SYNOPSIS
        Returns a row count from the ServiceNow Aggregate (stats) API.

    .DESCRIPTION
        GET /api/now/stats/{Table}?sysparm_count=true&sysparm_query=...
        Uses Invoke-SnRequest (retries, no credential logging). Parses
        result.stats.count from the response body.

    .PARAMETER Table
        ServiceNow table name (for example incident).

    .PARAMETER Query
        Encoded query string (sysparm_query).

    .PARAMETER Settings
        Settings object from Get-SnConfig (InstanceUrl, timeouts, retries).

    .PARAMETER Credential
        ServiceNow credential.

    .EXAMPLE
        Get-SnAggregateCount -Table incident -Query 'active=true' -Settings $s -Credential $c
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Table,

        [Parameter()]
        [string]$Query = '',

        [Parameter(Mandatory)]
        [pscustomobject]$Settings,

        [Parameter(Mandatory)]
        [pscredential]$Credential
    )

    $instanceUrl = ([string]$Settings.InstanceUrl).TrimEnd('/')
    if ([string]::IsNullOrWhiteSpace($instanceUrl) -or $instanceUrl -match '<instance>') {
        throw 'settings.InstanceUrl is not set. Replace the placeholder in config/settings.json.'
    }

    $qs = [System.Collections.Generic.List[string]]::new()
    $qs.Add('sysparm_count=true')
    if (-not [string]::IsNullOrWhiteSpace($Query)) {
        $qs.Add("sysparm_query=$([uri]::EscapeDataString($Query))")
    }

    $uri = "$instanceUrl/api/now/stats/${Table}?$($qs -join '&')"
    Write-SnLog -Level DEBUG -Message "Get-SnAggregateCount table=$Table"

    $response = Invoke-SnRequest -Uri $uri -Credential $Credential `
        -TimeoutSec ([int]$Settings.RequestTimeoutSec) `
        -MaxRetries ([int]$Settings.MaxRetries)

    $countRaw = $null
    $result = $null
    if ($null -ne $response.Body) {
        $result = $response.Body.PSObject.Properties['result']?.Value
    }
    if ($null -ne $result) {
        $stats = $result.PSObject.Properties['stats']?.Value
        if ($null -ne $stats) {
            $countRaw = $stats.PSObject.Properties['count']?.Value
        }
        if ($null -eq $countRaw) {
            $countRaw = $result.PSObject.Properties['count']?.Value
        }
    }

    if ($null -eq $countRaw -or [string]::IsNullOrWhiteSpace([string]$countRaw)) {
        throw "Aggregate API returned no count for table '$Table'."
    }

    $parsed = 0
    if (-not [int]::TryParse([string]$countRaw, [ref]$parsed)) {
        throw "Aggregate API count '$countRaw' is not an integer for table '$Table'."
    }

    return $parsed
}
