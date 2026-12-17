#Requires -Version 7.4
function Get-SnExcludedCompanies {
    <#
    .SYNOPSIS
        Loads companies whose name starts with CompanyExcludePrefix and builds the BSI clause.

    .DESCRIPTION
        Queries core_company with nameSTARTSWITH&lt;prefix&gt;, writes excluded_companies.csv
        under data/state, and returns Companies plus Clause (empty clause when none match).

    .PARAMETER Settings
        Settings object from Get-SnConfig.

    .PARAMETER Credential
        ServiceNow credential.

    .PARAMETER StateDirectory
        Directory for excluded_companies.csv (typically data/state).

    .PARAMETER ConfigRoot
        Optional config root forwarded to Get-SnTableRecords.

    .EXAMPLE
        Get-SnExcludedCompanies -Settings $cfg.Settings -Credential $cred -StateDirectory $stateDir
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Settings,

        [Parameter(Mandatory)]
        [pscredential]$Credential,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$StateDirectory,

        [Parameter()]
        [string]$ConfigRoot
    )

    $prefix = [string]$Settings.CompanyExcludePrefix
    if ([string]::IsNullOrWhiteSpace($prefix)) {
        throw 'settings.CompanyExcludePrefix is required for extract exclusion.'
    }

    $query = "nameSTARTSWITH$prefix"
    $params = @{
        Table      = 'core_company'
        Query      = $query
        Fields     = 'sys_id,name'
        Settings   = $Settings
        Credential = $Credential
    }
    if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
        $params['ConfigRoot'] = $ConfigRoot
    }

    Write-SnLog -Level INFO -Message "Querying core_company for nameSTARTSWITH$prefix"
    $companies = @(Get-SnTableRecords @params)

    if (-not (Test-Path -LiteralPath $StateDirectory)) {
        New-Item -ItemType Directory -Path $StateDirectory -Force | Out-Null
    }

    $csvPath = Join-Path $StateDirectory 'excluded_companies.csv'
    Export-SnCsv -InputObject $companies -Path $csvPath
    Write-SnLog -Level INFO -Message "Wrote $($companies.Count) excluded companies to $csvPath"

    $ids = @(
        $companies |
            ForEach-Object { [string]$_.sys_id } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
    $clause = New-SnBsiExclusionClause -CompanySysIds $ids

    [pscustomobject]@{
        Companies = $companies
        Clause    = $clause
        Path      = $csvPath
    }
}
