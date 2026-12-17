#Requires -Version 7.4
function Test-SnAccess {
    <#
    .SYNOPSIS
        Probes ServiceNow table readability for first-response and extract sources.

    .DESCRIPTION
        For each of incident, sc_req_item, sc_task, sys_journal_field, sys_audit,
        metric_instance, core_company, and sys_user, requests sysparm_limit=1 and
        records Readable true/false with the HTTP status. Writes data/state/access.json
        for the transform to choose a first-response source. Default auth is browser
        session (Chrome interactive login); pass -Credential for Basic auth tests.

    .PARAMETER ConfigRoot
        Optional config folder.

    .PARAMETER Credential
        Optional Basic-auth credential.

    .PARAMETER Session
        Optional browser session from Connect-SnBrowserSession.

    .PARAMETER Settings
        Optional settings object.

    .PARAMETER DataRoot
        Optional data root override (defaults to settings.DataRoot under the repo).

    .EXAMPLE
        Test-SnAccess
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [string]$ConfigRoot,

        [Parameter()]
        [pscredential]$Credential,

        [Parameter()]
        [pscustomobject]$Session,

        [Parameter()]
        [pscustomobject]$Settings,

        [Parameter()]
        [string]$DataRoot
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

    $auth = Resolve-SnAuth -Settings $Settings -ConfigRoot $ConfigRoot -Session $Session -Credential $Credential
    $Session = $auth.Session
    $Credential = $auth.Credential

    try {
        if ([string]::IsNullOrWhiteSpace($DataRoot)) {
            $DataRoot = [string]$Settings.DataRoot
            if (-not [System.IO.Path]::IsPathRooted($DataRoot)) {
                $DataRoot = Join-Path $script:SnMetricsRepoRoot $DataRoot
            }
        }

        $instanceUrl = ([string]$Settings.InstanceUrl).TrimEnd('/')
        if ([string]::IsNullOrWhiteSpace($instanceUrl) -or $instanceUrl -match '<instance>') {
            throw 'settings.InstanceUrl is not set. Replace the placeholder in config/settings.json.'
        }

        $tables = @(
            'incident'
            'sc_req_item'
            'sc_task'
            'sys_journal_field'
            'sys_audit'
            'metric_instance'
            'core_company'
            'sys_user'
        )

        $results = [System.Collections.Generic.List[object]]::new()
        Write-SnLog -Level INFO -Message 'Test-SnAccess starting table probes.'

        foreach ($table in $tables) {
            $uri = "$instanceUrl/api/now/table/${table}?sysparm_limit=1&sysparm_display_value=false&sysparm_exclude_reference_link=true"
            $readable = $false
            $status = 0
            $errorMessage = $null

            try {
                $response = Invoke-SnRequestWithAuth -Uri $uri -Session $Session -Credential $Credential `
                    -TimeoutSec ([int]$Settings.RequestTimeoutSec) `
                    -MaxRetries 0 `
                    -ReturnErrorResponse
                $status = [int]$response.StatusCode
                $readable = ($status -eq 200)
                if (-not $readable) {
                    $errorMessage = "HTTP $status"
                    Write-SnLog -Level WARN -Message "Test-SnAccess table=$table not readable: HTTP $status"
                }
            }
            catch {
                $errorMessage = $_.Exception.Message
                if ($errorMessage -match 'HTTP (?<code>\d{3})') {
                    $status = [int]$Matches['code']
                }
                elseif ($errorMessage -match '\(HTTP (?<code>\d{3})\)') {
                    $status = [int]$Matches['code']
                }
                $readable = $false
                Write-SnLog -Level WARN -Message "Test-SnAccess table=$table not readable: $errorMessage"
            }

            $entry = [pscustomobject]@{
                Table      = $table
                Readable   = [bool]$readable
                StatusCode = $status
                CheckedAt  = (Get-Date).ToUniversalTime().ToString('o')
            }
            if ($errorMessage) {
                $entry | Add-Member -NotePropertyName Error -NotePropertyValue $errorMessage
            }

            $results.Add($entry)
            Write-SnLog -Level INFO -Message ("Test-SnAccess table={0} readable={1} status={2}" -f $table, $readable, $status)
        }

        $stateDir = Join-Path $DataRoot 'state'
        if (-not (Test-Path -LiteralPath $stateDir)) {
            New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
        }

        $outPath = Join-Path $stateDir 'access.json'
        $json = $results | ConvertTo-Json -Depth 5
        $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
        [System.IO.File]::WriteAllText($outPath, $json + [Environment]::NewLine, $utf8NoBom)
        Write-SnLog -Level INFO -Message "Wrote access probe results to $outPath"

        return $results.ToArray()
    }
    finally {
        if ($auth.OwnsSession -and $null -ne $auth.Session) {
            Disconnect-SnBrowserSession -Session $auth.Session
        }
    }
}
