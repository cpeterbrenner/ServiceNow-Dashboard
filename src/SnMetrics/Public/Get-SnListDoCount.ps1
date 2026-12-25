#Requires -Version 7.4
function Get-SnListDoCount {
    <#
    .SYNOPSIS
        Counts ServiceNow rows via Chrome list.do CSV export (Browser auth path).

    .DESCRIPTION
        Downloads a minimal CSV for the given table/query and returns the row count.
        Used by reconciliation when AuthMode=Browser instead of the Aggregate API.
        When -CompanyExcludePrefix or -CompanyExcludeContains is set, exports
        company.name as well and drops rows whose company name is excluded by
        Test-SnCompanyExcluded. Empty company is kept. When -OpenedByExcludeName
        is set, also exports opener fields and short_description, then drops
        matching opener rows unless the short description contains the keep phrase.
        list.do encoded queries do not reliably apply name filters, so exclusion
        is enforced client-side to match transform scope.

    .PARAMETER InstanceUrl
        ServiceNow instance base URL.

    .PARAMETER Table
        Table name (incident or sc_req_item).

    .PARAMETER Query
        Unescaped sysparm_query.

    .PARAMETER DestinationPath
        Staging path for the downloaded CSV.

    .PARAMETER ProfileDirectory
        Chrome --user-data-dir from Request-SnChromeLogin.

    .PARAMETER TimeoutSec
        Download wait timeout.

    .PARAMETER ChromePath
        Optional chrome.exe path.

    .PARAMETER DownloadsFolder
        Optional Downloads folder override.

    .PARAMETER CompanyExcludePrefix
        When set (for example BSI), exclude matching company.name rows after download.

    .PARAMETER CompanyExcludeContains
        Company-name phrases excluded when company.name contains them.

    .PARAMETER OpenedByExcludeName
        When set (for example Guest Guest), exclude matching opener rows after download.

    .PARAMETER KeepShortDescription
        Short description phrase that keeps a matching opener in the count.
        Default BSP New Hire Equipment Request.

    .EXAMPLE
        Get-SnListDoCount -InstanceUrl $url -Table incident -Query $q -DestinationPath $path -ProfileDirectory $profile -CompanyExcludePrefix 'BSI'
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$InstanceUrl,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Table,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Query,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$DestinationPath,

        [Parameter()]
        [string]$ProfileDirectory,

        [Parameter()]
        [ValidateRange(1, 7200)]
        [int]$TimeoutSec = 600,

        [Parameter()]
        [string]$ChromePath,

        [Parameter()]
        [string]$DownloadsFolder,

        [Parameter()]
        [string]$CompanyExcludePrefix,

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [string[]]$CompanyExcludeContains,

        [Parameter()]
        [string]$OpenedByExcludeName,

        [Parameter()]
        [string]$KeepShortDescription = 'BSP New Hire Equipment Request'
    )

    $fieldList = [System.Collections.Generic.List[string]]::new()
    $fieldList.Add('sys_id')
    $excludePrefix = if ([string]::IsNullOrWhiteSpace($CompanyExcludePrefix)) {
        ''
    }
    else {
        $CompanyExcludePrefix.Trim()
    }
    $excludeContains = @(
        @($CompanyExcludeContains) |
            ForEach-Object { [string]$_ } |
            ForEach-Object { $_.Trim() } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
    $companySettings = [pscustomobject]@{
        CompanyExcludePrefix   = $excludePrefix
        CompanyExcludeContains = $excludeContains
    }
    $openedByExcludeName = if ([string]::IsNullOrWhiteSpace($OpenedByExcludeName)) {
        ''
    }
    else {
        $OpenedByExcludeName.Trim()
    }
    $filterCompany = -not [string]::IsNullOrWhiteSpace($excludePrefix) -or $excludeContains.Count -gt 0
    if ($filterCompany) {
        $fieldList.Add('company.name')
    }
    if (-not [string]::IsNullOrWhiteSpace($openedByExcludeName)) {
        $fieldList.Add('opened_by')
        $fieldList.Add('opened_by.name')
        $fieldList.Add('short_description')
    }
    $fields = $fieldList -join ','

    $exportParams = @{
        InstanceUrl     = $InstanceUrl
        Table           = $Table
        Query           = $Query
        Fields          = $fields
        DestinationPath = $DestinationPath
        TimeoutSec      = $TimeoutSec
    }
    if (-not [string]::IsNullOrWhiteSpace($ProfileDirectory)) {
        $exportParams['ProfileDirectory'] = $ProfileDirectory
    }
    if (-not [string]::IsNullOrWhiteSpace($ChromePath)) {
        $exportParams['ChromePath'] = $ChromePath
    }
    if (-not [string]::IsNullOrWhiteSpace($DownloadsFolder)) {
        $exportParams['DownloadsFolder'] = $DownloadsFolder
    }

    $rows = @(Invoke-SnListDoCsvExport @exportParams)
    $needsFilter = $filterCompany -or
        -not [string]::IsNullOrWhiteSpace($openedByExcludeName)
    if (-not $needsFilter -or $rows.Count -eq 0) {
        return $rows.Count
    }

    $kept = @(
        $rows | Where-Object {
            if ($filterCompany) {
                $companyName = Get-SnRowProperty -Row $_ -Name 'company.name'
                if ([string]::IsNullOrWhiteSpace($companyName)) {
                    $companyName = Get-SnRowProperty -Row $_ -Name 'company'
                }
                if (Test-SnCompanyExcluded -CompanyName $companyName -Settings $companySettings) {
                    return $false
                }
            }
            if (-not [string]::IsNullOrWhiteSpace($openedByExcludeName) -and
                (Test-SnOpenedByExcluded -Row $_ -OpenedByExcludeName $openedByExcludeName -KeepShortDescription $KeepShortDescription)) {
                return $false
            }
            return $true
        }
    )
    return $kept.Count
}
