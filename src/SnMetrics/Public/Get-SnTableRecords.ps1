#Requires -Version 7.4
function Get-SnTableRecords {
    <#
    .SYNOPSIS
        Retrieves all matching rows from a ServiceNow table via the Table API.

    .DESCRIPTION
        GET /api/now/table/{Table} with sysparm_query (appends ^ORDERBYsys_id), fields,
        limit, offset, display_value=false, and exclude_reference_link=true. Pages using
        the Link rel=next header — never stops on a short page alone (ACL filtering).
        Logs pages, rows, and elapsed time; warns if total rows differ from X-Total-Count.

    .PARAMETER Table
        ServiceNow table name (for example incident).

    .PARAMETER Query
        Encoded query string (sysparm_query). ORDERBYsys_id is appended when missing.

    .PARAMETER Fields
        Comma-separated sysparm_fields list.

    .PARAMETER PageSize
        Page size (sysparm_limit). Defaults to settings.PageSize.

    .PARAMETER ConfigRoot
        Optional config folder for settings and credentials.

    .PARAMETER Credential
        Optional Basic-auth credential (tests / AuthMode=Basic). Prefer -Session for SSO.

    .PARAMETER Session
        Optional browser session from Connect-SnBrowserSession (cookie auth).

    .PARAMETER Settings
        Optional settings object (skips Get-SnConfig when provided with auth).

    .EXAMPLE
        Get-SnTableRecords -Table incident -Query 'active=true' -Fields 'sys_id,number'
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Table,

        [Parameter()]
        [string]$Query = '',

        [Parameter()]
        [string]$Fields = '',

        [Parameter()]
        [ValidateRange(1, 10000)]
        [int]$PageSize,

        [Parameter()]
        [string]$ConfigRoot,

        [Parameter()]
        [pscredential]$Credential,

        [Parameter()]
        [pscustomobject]$Session,

        [Parameter()]
        [pscustomobject]$Settings
    )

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

    if (-not $PSBoundParameters.ContainsKey('PageSize') -or $PageSize -le 0) {
        $PageSize = [int]$Settings.PageSize
    }

    $auth = Resolve-SnAuth -Settings $Settings -ConfigRoot $ConfigRoot -Session $Session -Credential $Credential
    $Session = $auth.Session
    $Credential = $auth.Credential

    try {
        $baseQuery = $Query
        if ($baseQuery -notmatch '(?i)ORDERBY') {
            if ([string]::IsNullOrWhiteSpace($baseQuery)) {
                $baseQuery = 'ORDERBYsys_id'
            }
            else {
                $baseQuery = "$baseQuery^ORDERBYsys_id"
            }
        }

        $instanceUrl = ([string]$Settings.InstanceUrl).TrimEnd('/')
        if ([string]::IsNullOrWhiteSpace($instanceUrl) -or $instanceUrl -match '<instance>') {
            throw 'settings.InstanceUrl is not set. Replace the placeholder in config/settings.json.'
        }

        $allRows = [System.Collections.Generic.List[object]]::new()
        $offset = 0
        $page = 0
        $expectedTotal = $null
        $sw = [System.Diagnostics.Stopwatch]::StartNew()

        Write-SnLog -Level INFO -Message "Get-SnTableRecords table=$Table pageSize=$PageSize starting."

        do {
            $page++
            $qs = [System.Collections.Generic.List[string]]::new()
            $qs.Add("sysparm_query=$([uri]::EscapeDataString($baseQuery))")
            if (-not [string]::IsNullOrWhiteSpace($Fields)) {
                $qs.Add("sysparm_fields=$([uri]::EscapeDataString($Fields))")
            }
            $qs.Add("sysparm_limit=$PageSize")
            $qs.Add("sysparm_offset=$offset")
            $qs.Add('sysparm_display_value=false')
            $qs.Add('sysparm_exclude_reference_link=true')

            $uri = "$instanceUrl/api/now/table/${Table}?$($qs -join '&')"

            $response = Invoke-SnRequestWithAuth -Uri $uri -Session $Session -Credential $Credential `
                -TimeoutSec ([int]$Settings.RequestTimeoutSec) `
                -MaxRetries ([int]$Settings.MaxRetries)

            $pageRows = @()
            if ($null -ne $response.Body -and $null -ne $response.Body.result) {
                $pageRows = @($response.Body.result)
            }

            foreach ($row in $pageRows) {
                $allRows.Add($row)
            }

            if ($page -eq 1) {
                $totalHeader = Get-SnHeaderValue -Headers $response.Headers -Name 'X-Total-Count'
                if (-not [string]::IsNullOrWhiteSpace($totalHeader) -and $totalHeader -match '^\d+$') {
                    $expectedTotal = [int]$totalHeader
                }
            }

            $linkHeader = Get-SnHeaderValue -Headers $response.Headers -Name 'Link'
            $hasNext = Test-SnLinkRelNext -LinkHeader $linkHeader

            Write-SnLog -Level DEBUG -Message ("table={0} page={1} rows={2} offset={3} hasNext={4}" -f `
                    $Table, $page, $pageRows.Count, $offset, $hasNext)

            $offset += $PageSize
        } while ($hasNext)

        $sw.Stop()
        Write-SnLog -Level INFO -Message ("Get-SnTableRecords table={0} pages={1} rows={2} elapsedMs={3}" -f `
                $Table, $page, $allRows.Count, $sw.ElapsedMilliseconds)

        if ($null -ne $expectedTotal -and $allRows.Count -ne $expectedTotal) {
            Write-SnLog -Level WARN -Message ("Row count {0} differs from X-Total-Count {1} for table {2}." -f `
                    $allRows.Count, $expectedTotal, $Table)
        }

        return $allRows.ToArray()
    }
    finally {
        if ($auth.OwnsSession -and $null -ne $auth.Session) {
            Disconnect-SnBrowserSession -Session $auth.Session
        }
    }
}
