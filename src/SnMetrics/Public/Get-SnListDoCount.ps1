#Requires -Version 7.4
function Get-SnListDoCount {
    <#
    .SYNOPSIS
        Counts ServiceNow rows via Chrome list.do CSV export (Browser auth path).

    .DESCRIPTION
        Downloads a minimal CSV (sys_id only) for the given table/query and returns
        the row count. Used by reconciliation when AuthMode=Browser instead of the
        Aggregate (stats) API.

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

    .EXAMPLE
        Get-SnListDoCount -InstanceUrl $url -Table incident -Query $q -DestinationPath $path -ProfileDirectory $profile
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
        [string]$DownloadsFolder
    )

    $exportParams = @{
        InstanceUrl     = $InstanceUrl
        Table           = $Table
        Query           = $Query
        Fields          = 'sys_id'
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
    return $rows.Count
}
