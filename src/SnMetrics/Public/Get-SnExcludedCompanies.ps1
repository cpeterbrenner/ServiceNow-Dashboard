#Requires -Version 7.4
function Get-SnExcludedCompanies {
    <#
    .SYNOPSIS
        Loads companies whose name starts with CompanyExcludePrefix and builds the BSI clause.

    .DESCRIPTION
        Queries core_company with nameSTARTSWITH&lt;prefix&gt;, writes excluded_companies.csv
        under data/state, and returns Companies plus Clause (empty clause when none match).
        When -Transport is ListDo (AuthMode=Browser extract), uses Chrome list.do CSV
        download. When Rest, uses the Table API (Basic auth or cookie session).

    .PARAMETER Settings
        Settings object from Get-SnConfig.

    .PARAMETER Credential
        Optional Basic-auth credential (Rest transport).

    .PARAMETER Session
        Optional browser cookie session (Rest transport).

    .PARAMETER StateDirectory
        Directory for excluded_companies.csv (typically data/state).

    .PARAMETER ConfigRoot
        Optional config root forwarded to Get-SnTableRecords.

    .PARAMETER Transport
        ListDo (Chrome CSV) or Rest (Table API). Default Rest.

    .PARAMETER ChromePath
        Optional chrome.exe for ListDo.

    .PARAMETER ProfileDirectory
        Chrome user-data-dir for ListDo.

    .PARAMETER DownloadsFolder
        Downloads folder for ListDo.

    .PARAMETER CsvTimeoutSec
        Download wait timeout for ListDo.

    .EXAMPLE
        Get-SnExcludedCompanies -Settings $cfg.Settings -Transport ListDo -StateDirectory $stateDir
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Settings,

        [Parameter()]
        [pscredential]$Credential,

        [Parameter()]
        [pscustomobject]$Session,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$StateDirectory,

        [Parameter()]
        [string]$ConfigRoot,

        [Parameter()]
        [ValidateSet('ListDo', 'Rest')]
        [string]$Transport = 'Rest',

        [Parameter()]
        [string]$ChromePath,

        [Parameter()]
        [string]$ProfileDirectory,

        [Parameter()]
        [string]$DownloadsFolder,

        [Parameter()]
        [ValidateRange(1, 7200)]
        [int]$CsvTimeoutSec = 600
    )

    $prefix = [string]$Settings.CompanyExcludePrefix
    if ([string]::IsNullOrWhiteSpace($prefix)) {
        throw 'settings.CompanyExcludePrefix is required for extract exclusion.'
    }

    $query = "nameSTARTSWITH$prefix"
    $fields = 'sys_id,name'

    Write-SnLog -Level INFO -Message "Querying core_company for nameSTARTSWITH$prefix (transport=$Transport)"

    if ($Transport -eq 'ListDo') {
        if (-not (Test-Path -LiteralPath $StateDirectory)) {
            New-Item -ItemType Directory -Path $StateDirectory -Force | Out-Null
        }
        $csvPath = Join-Path $StateDirectory 'excluded_companies.csv'
        $exportParams = @{
            InstanceUrl     = [string]$Settings.InstanceUrl
            Table           = 'core_company'
            Query           = $query
            Fields          = $fields
            DestinationPath = $csvPath
            TimeoutSec      = $CsvTimeoutSec
        }
        if (-not [string]::IsNullOrWhiteSpace($ChromePath)) {
            $exportParams['ChromePath'] = $ChromePath
        }
        if (-not [string]::IsNullOrWhiteSpace($ProfileDirectory)) {
            $exportParams['ProfileDirectory'] = $ProfileDirectory
        }
        if (-not [string]::IsNullOrWhiteSpace($DownloadsFolder)) {
            $exportParams['DownloadsFolder'] = $DownloadsFolder
        }
        $companies = @(Invoke-SnListDoCsvExport @exportParams)
    }
    else {
        $params = @{
            Table    = 'core_company'
            Query    = $query
            Fields   = $fields
            Settings = $Settings
        }
        if ($null -ne $Credential) {
            $params['Credential'] = $Credential
        }
        if ($null -ne $Session) {
            $params['Session'] = $Session
        }
        if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
            $params['ConfigRoot'] = $ConfigRoot
        }

        $companies = @(Get-SnTableRecords @params)

        if (-not (Test-Path -LiteralPath $StateDirectory)) {
            New-Item -ItemType Directory -Path $StateDirectory -Force | Out-Null
        }

        $csvPath = Join-Path $StateDirectory 'excluded_companies.csv'
        Export-SnCsv -InputObject $companies -Path $csvPath
    }

    Write-SnLog -Level INFO -Message "Wrote $($companies.Count) excluded companies to $csvPath"

    $ids = @(
        $companies |
            ForEach-Object { [string]$_.sys_id } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )

    # list.do URLs cannot carry a multi-kilobyte companyNOT IN list; use name-prefix LIKE.
    if ($Transport -eq 'ListDo') {
        $clause = New-SnBsiExclusionClause -CompanyExcludePrefix $prefix
        Write-SnLog -Level INFO -Message (
            "ListDo BSI clause uses company.nameNOT LIKE${prefix}% (ids=$($ids.Count), clauseLen=$($clause.Length))."
        )
    }
    else {
        $clause = New-SnBsiExclusionClause -CompanySysIds $ids
    }

    [pscustomobject]@{
        Companies = $companies
        Clause    = $clause
        Path      = $csvPath
    }
}
