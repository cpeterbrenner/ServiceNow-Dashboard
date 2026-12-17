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
        company is kept. list.do encoded queries do not reliably apply
        company.name NOT LIKE, so exclusion is enforced client-side to match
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
        [string]$CompanyExcludePrefix
    )

    $fields = 'sys_id'
    $excludePrefix = if ([string]::IsNullOrWhiteSpace($CompanyExcludePrefix)) {
        ''
    }
    else {
        $CompanyExcludePrefix.Trim()
    }
    if (-not [string]::IsNullOrWhiteSpace($excludePrefix)) {
        $fields = 'sys_id,company.name'
    }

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
    if ([string]::IsNullOrWhiteSpace($excludePrefix) -or $rows.Count -eq 0) {
        return $rows.Count
    }

    $kept = @(
        $rows | Where-Object {
            $companyName = Get-SnRowProperty -Row $_ -Name 'company.name'
            if ([string]::IsNullOrWhiteSpace($companyName)) {
                $companyName = Get-SnRowProperty -Row $_ -Name 'company'
            }
            if ([string]::IsNullOrWhiteSpace($companyName)) {
                $true
            }
            else {
                -not $companyName.StartsWith($excludePrefix, [System.StringComparison]::OrdinalIgnoreCase)
            }
        }
    )
    return $kept.Count
}
