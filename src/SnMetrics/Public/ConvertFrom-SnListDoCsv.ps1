#Requires -Version 7.4
function ConvertFrom-SnListDoCsv {
    <#
    .SYNOPSIS
        Imports a ServiceNow list.do CSV and normalizes headers to API field names.

    .DESCRIPTION
        list.do CSV exports often use dictionary labels as headers. When headers already
        match the requested field names, rows are returned as-is. Otherwise columns are
        mapped by position to the sysparm_fields list (ServiceNow emits fields in that
        order). Empty files return an empty array.

    .PARAMETER Path
        Path to the downloaded CSV.

    .PARAMETER Fields
        Comma-separated field list (or array) that was passed as sysparm_fields.

    .EXAMPLE
        ConvertFrom-SnListDoCsv -Path .\incident.csv -Fields (Get-SnExtractFieldList -Table incident)
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory)]
        [object]$Fields
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        throw "CSV file not found: $Path"
    }

    $info = Get-Item -LiteralPath $Path
    if ($info.Length -eq 0) {
        return @()
    }

    # Wrap if/else in @() so a single field stays an array under StrictMode
    # (PowerShell unwraps one-element arrays returned from if/else).
    $fieldNames = @(
        if ($Fields -is [System.Array]) {
            $Fields | ForEach-Object { [string]$_.Trim() } | Where-Object { $_ }
        }
        else {
            ([string]$Fields) -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }
        }
    )

    if ($fieldNames.Count -eq 0) {
        throw 'Fields is required to normalize list.do CSV headers.'
    }

    $rows = @(Import-Csv -LiteralPath $Path -Encoding utf8)
    if ($rows.Count -eq 0) {
        return @()
    }

    $headers = @($rows[0].PSObject.Properties.Name)
    $normalizedHeaders = @($headers | ForEach-Object { $_.Trim() })
    $fieldSet = [System.Collections.Generic.HashSet[string]]::new(
        [string[]]$fieldNames,
        [System.StringComparer]::OrdinalIgnoreCase
    )

    $headersAreFields = $true
    foreach ($header in $normalizedHeaders) {
        if (-not $fieldSet.Contains($header)) {
            $headersAreFields = $false
            break
        }
    }

    if ($headersAreFields) {
        return @($rows)
    }

    if ($normalizedHeaders.Count -ne $fieldNames.Count) {
        Write-SnLog -Level WARN -Message (
            "list.do CSV header count ($($normalizedHeaders.Count)) does not match field count " +
            "($($fieldNames.Count)); mapping by position up to the shorter length."
        )
    }

    $mapCount = [Math]::Min($normalizedHeaders.Count, $fieldNames.Count)
    $result = foreach ($row in $rows) {
        $props = [ordered]@{}
        for ($i = 0; $i -lt $mapCount; $i++) {
            $props[$fieldNames[$i]] = $row.($headers[$i])
        }
        [pscustomobject]$props
    }

    return @($result)
}
