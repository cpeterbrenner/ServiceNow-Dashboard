#Requires -Version 7.4
function New-SnListDoExportUrl {
    <#
    .SYNOPSIS
        Builds a ServiceNow list.do CSV export URL for Chrome download.

    .DESCRIPTION
        Mirrors the working KPI export pattern:
        {InstanceUrl}/{table}_list.do?CSV&sysparm_query={encoded}&sysparm_fields={fields}
        Query is URI-escaped; fields are joined with commas. Appends ORDERBYsys_id when
        the query does not already contain an ORDERBY clause.

    .PARAMETER InstanceUrl
        ServiceNow instance base URL (no trailing slash required).

    .PARAMETER Table
        Table name (for example incident or sc_req_item).

    .PARAMETER Query
        Encoded query string (unescaped). Built by New-SnTicketQuery for tickets.

    .PARAMETER Fields
        Comma-separated sysparm_fields list, or a string array of field names.

    .PARAMETER AppendOrderBySysId
        When true (default), appends ^ORDERBYsys_id unless ORDERBY is already present.

    .EXAMPLE
        New-SnListDoExportUrl -InstanceUrl 'https://example.service-now.com' `
            -Table incident -Query 'active=true' -Fields 'sys_id,number'
    #>
    [CmdletBinding()]
    [OutputType([string])]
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
        [object]$Fields,

        [Parameter()]
        [bool]$AppendOrderBySysId = $true
    )

    $instance = $InstanceUrl.Trim().TrimEnd('/')
    if ([string]::IsNullOrWhiteSpace($instance) -or $instance -match '<instance>') {
        throw 'InstanceUrl is not set. Replace the placeholder in config/settings.json.'
    }

    $tableName = $Table.Trim()
    if ($tableName -match '[^\w]') {
        throw "Table name '$Table' is invalid for list.do export."
    }

    $fieldList = if ($Fields -is [System.Array]) {
        (@($Fields | ForEach-Object { [string]$_ } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })) -join ','
    }
    else {
        [string]$Fields
    }

    if ([string]::IsNullOrWhiteSpace($fieldList)) {
        throw 'Fields is required for list.do CSV export.'
    }

    $queryText = [string]$Query
    if ($AppendOrderBySysId -and $queryText -notmatch 'ORDERBY') {
        if ([string]::IsNullOrWhiteSpace($queryText)) {
            $queryText = 'ORDERBYsys_id'
        }
        else {
            $queryText = "$queryText^ORDERBYsys_id"
        }
    }

    $encodedQuery = [uri]::EscapeDataString($queryText)
    $url = "$instance/${tableName}_list.do?CSV&sysparm_query=$encodedQuery&sysparm_fields=$fieldList"
    if ($url.Length -gt 2000) {
        Write-SnLog -Level WARN -Message (
            "list.do export URL is $($url.Length) characters (over 2000). Chrome or ServiceNow may truncate the query and return zero rows."
        )
    }
    return $url
}
