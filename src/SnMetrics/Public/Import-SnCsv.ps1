#Requires -Version 7.4
function Import-SnCsv {
    <#
    .SYNOPSIS
        Imports a CSV file or returns an empty array when missing/empty.

    .PARAMETER Path
        CSV path to read.

    .EXAMPLE
        Import-SnCsv -Path ./data/raw/incident.csv
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return @()
    }

    $info = Get-Item -LiteralPath $Path
    if ($info.Length -eq 0) {
        return @()
    }

    return @(Import-Csv -LiteralPath $Path -Encoding utf8)
}
