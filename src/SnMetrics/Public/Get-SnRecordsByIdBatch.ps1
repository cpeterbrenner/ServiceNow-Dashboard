#Requires -Version 7.4
function Get-SnRecordsByIdBatch {
    <#
    .SYNOPSIS
        Fetches ServiceNow rows for many IDs using IN-batches of 100.

    .DESCRIPTION
        Splits -Ids into batches of 100 and queries IdFieldIN<id list> for each batch,
        optionally appending -ExtraQuery with ^. Used for journal, audit, and catalog
        task lookups keyed by parent ticket sys_ids.

    .PARAMETER Table
        ServiceNow table name.

    .PARAMETER IdField
        Field used for the IN clause (for example sys_id or element_id).

    .PARAMETER Ids
        Collection of ID values to query.

    .PARAMETER ExtraQuery
        Additional encoded query fragment appended with ^.

    .PARAMETER Fields
        Comma-separated sysparm_fields list.

    .PARAMETER ConfigRoot
        Optional config folder.

    .PARAMETER Credential
        Optional Basic-auth credential.

    .PARAMETER Session
        Optional browser session (cookie auth).

    .PARAMETER Settings
        Optional settings object.

    .PARAMETER PageSize
        Optional page size forwarded to Get-SnTableRecords.

    .EXAMPLE
        Get-SnRecordsByIdBatch -Table sc_task -IdField request_item -Ids $ritmIds -Fields 'sys_id,request_item'
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Table,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$IdField,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Ids,

        [Parameter()]
        [string]$ExtraQuery = '',

        [Parameter()]
        [string]$Fields = '',

        [Parameter()]
        [string]$ConfigRoot,

        [Parameter()]
        [pscredential]$Credential,

        [Parameter()]
        [pscustomobject]$Session,

        [Parameter()]
        [pscustomobject]$Settings,

        [Parameter()]
        [ValidateRange(1, 10000)]
        [int]$PageSize
    )

    $uniqueIds = @(
        $Ids |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
            Select-Object -Unique
    )

    if ($uniqueIds.Count -eq 0) {
        Write-SnLog -Level INFO -Message "Get-SnRecordsByIdBatch table=${Table}: no IDs; returning empty."
        return @()
    }

    $batchSize = 100
    $all = [System.Collections.Generic.List[object]]::new()
    $batchCount = [Math]::Ceiling($uniqueIds.Count / [double]$batchSize)
    Write-SnLog -Level INFO -Message "Get-SnRecordsByIdBatch table=$Table ids=$($uniqueIds.Count) batches=$batchCount."

    for ($i = 0; $i -lt $uniqueIds.Count; $i += $batchSize) {
        $take = [Math]::Min($batchSize, $uniqueIds.Count - $i)
        $batch = $uniqueIds[$i..($i + $take - 1)]
        $idList = $batch -join ','
        $query = "${IdField}IN${idList}"
        if (-not [string]::IsNullOrWhiteSpace($ExtraQuery)) {
            $query = "$query^$ExtraQuery"
        }

        $params = @{
            Table = $Table
            Query = $query
            Fields = $Fields
        }
        if ($PSBoundParameters.ContainsKey('PageSize')) {
            $params['PageSize'] = $PageSize
        }
        if (-not [string]::IsNullOrWhiteSpace($ConfigRoot)) {
            $params['ConfigRoot'] = $ConfigRoot
        }
        if ($null -ne $Credential) {
            $params['Credential'] = $Credential
        }
        if ($null -ne $Session) {
            $params['Session'] = $Session
        }
        if ($null -ne $Settings) {
            $params['Settings'] = $Settings
        }

        $rows = Get-SnTableRecords @params
        foreach ($row in @($rows)) {
            $all.Add($row)
        }
    }

    Write-SnLog -Level INFO -Message "Get-SnRecordsByIdBatch table=$Table returned $($all.Count) rows."
    return $all.ToArray()
}
