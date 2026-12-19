#Requires -Version 7.4
function Get-SnListDoCount {
    <#
    .SYNOPSIS
        Counts ServiceNow rows via Chrome list.do CSV export (Browser auth path).

    .DESCRIPTION
        Downloads a minimal CSV for the given table/query and returns the row count.
        Used by reconciliation when AuthMode=Browser instead of the Aggregate API.
        When -CompanyExcludePrefix is set, exports company.name as well and drops
        rows whose company name starts with that prefix (case-insensitive). Empty
        company is kept. When -OpenedByExcludeName is set, also exports opener
        fields and drops matching rows. list.do encoded queries do not reliably
        apply name filters, so exclusion is enforced client-side to match
        transform scope.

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

    .PARAMETER OpenedByExcludeName
        When set (for example Guest Guest), exclude matching opener rows after download.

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
        [string]$OpenedByExcludeName
    )

    $fieldList = [System.Collections.Generic.List[string]]::new()
    $fieldList.Add('sys_id')
    $excludePrefix = if ([string]::IsNullOrWhiteSpace($CompanyExcludePrefix)) {
        ''
    }
    else {
        $CompanyExcludePrefix.Trim()
    }
    $openedByExcludeName = if ([string]::IsNullOrWhiteSpace($OpenedByExcludeName)) {
        ''
    }
    else {
        $OpenedByExcludeName.Trim()
    }
    if (-not [string]::IsNullOrWhiteSpace($excludePrefix)) {
        $fieldList.Add('company.name')
    }
    if (-not [string]::IsNullOrWhiteSpace($openedByExcludeName)) {
        $fieldList.Add('opened_by')
        $fieldList.Add('opened_by.name')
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
    $needsFilter = -not [string]::IsNullOrWhiteSpace($excludePrefix) -or
        -not [string]::IsNullOrWhiteSpace($openedByExcludeName)
    if (-not $needsFilter -or $rows.Count -eq 0) {
        return $rows.Count
    }

    $kept = @(
        $rows | Where-Object {
            if (-not [string]::IsNullOrWhiteSpace($excludePrefix)) {
                $companyName = Get-SnRowProperty -Row $_ -Name 'company.name'
                if ([string]::IsNullOrWhiteSpace($companyName)) {
                    $companyName = Get-SnRowProperty -Row $_ -Name 'company'
                }
                if (-not [string]::IsNullOrWhiteSpace($companyName) -and
                    $companyName.StartsWith($excludePrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
                    return $false
                }
            }
            if (-not [string]::IsNullOrWhiteSpace($openedByExcludeName) -and
                (Test-SnOpenedByExcluded -Row $_ -OpenedByExcludeName $openedByExcludeName)) {
                return $false
            }
            return $true
        }
    )
    return $kept.Count
}
