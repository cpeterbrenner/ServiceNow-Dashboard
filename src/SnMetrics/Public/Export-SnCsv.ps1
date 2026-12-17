#Requires -Version 7.4
function Export-SnCsv {
    <#
    .SYNOPSIS
        Writes objects to a UTF-8 (no BOM) CSV file with a header row.

    .DESCRIPTION
        Creates the parent directory when needed. Empty input writes an empty file
        unless -ColumnNames is supplied, in which case a header-only CSV is written
        (so Power BI typed queries can load zero-row curated tables).

    .PARAMETER InputObject
        Rows to export.

    .PARAMETER Path
        Destination CSV path.

    .PARAMETER ColumnNames
        Optional header columns used when InputObject is empty.

    .EXAMPLE
        Export-SnCsv -InputObject $rows -Path ./data/raw/incident.csv
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$InputObject = @(),

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter()]
        [AllowEmptyCollection()]
        [string[]]$ColumnNames = @()
    )

    $dir = Split-Path -Parent $Path
    if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }

    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    $rows = @($InputObject | Where-Object { $null -ne $_ })
    if ($rows.Count -eq 0) {
        $names = @($ColumnNames | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        if ($names.Count -gt 0) {
            $header = ($names | ForEach-Object {
                    '"' + ([string]$_).Replace('"', '""') + '"'
                }) -join ','
            [System.IO.File]::WriteAllText($Path, $header + [Environment]::NewLine, $utf8NoBom)
        }
        else {
            [System.IO.File]::WriteAllText($Path, '', $utf8NoBom)
        }
        return
    }

    # PowerShell 7+: -NoTypeInformation is obsolete (omitting #TYPE is already the default).
    $rows | Export-Csv -LiteralPath $Path -Encoding utf8NoBOM
}
