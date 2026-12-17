#Requires -Version 7.4
function Write-SnRunLog {
    <#
    .SYNOPSIS
        Appends one extract/transform run row to data/curated/RunLog.csv.

    .DESCRIPTION
        Columns: RunId, StartedAtUtc, EndedAtUtc, Mode, RowsByTable, Status, WatermarkUtc.
        Creates the file with a header when missing.

    .PARAMETER Path
        Path to RunLog.csv.

    .PARAMETER RunId
        Unique run identifier.

    .PARAMETER StartedAtUtc
        Run start (UTC).

    .PARAMETER EndedAtUtc
        Run end (UTC).

    .PARAMETER Mode
        Resolved extract mode (Full or Incremental).

    .PARAMETER RowsByTable
        Compact summary such as incident=10;sc_req_item=5.

    .PARAMETER Status
        Success or Failed.

    .PARAMETER WatermarkUtc
        Watermark summary string written for the run (may be blank on failure).

    .EXAMPLE
        Write-SnRunLog -Path $path -RunId $id -StartedAtUtc $s -EndedAtUtc $e `
            -Mode Full -RowsByTable 'incident=1' -Status Success -WatermarkUtc $wm
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$RunId,

        [Parameter(Mandatory)]
        [datetime]$StartedAtUtc,

        [Parameter(Mandatory)]
        [datetime]$EndedAtUtc,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Mode,

        [Parameter()]
        [string]$RowsByTable = '',

        [Parameter(Mandatory)]
        [ValidateSet('Success', 'Failed')]
        [string]$Status,

        [Parameter()]
        [string]$WatermarkUtc = ''
    )

    $dir = Split-Path -Parent $Path
    if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }

    $row = [pscustomobject]@{
        RunId         = $RunId
        StartedAtUtc  = $StartedAtUtc.ToUniversalTime().ToString('o')
        EndedAtUtc    = $EndedAtUtc.ToUniversalTime().ToString('o')
        Mode          = $Mode
        RowsByTable   = $RowsByTable
        Status        = $Status
        WatermarkUtc  = $WatermarkUtc
    }

    $writeHeader = -not (Test-Path -LiteralPath $Path) -or ((Get-Item -LiteralPath $Path).Length -eq 0)
    if ($writeHeader) {
        @($row) | Export-Csv -LiteralPath $Path -NoTypeInformation -Encoding utf8NoBOM
    }
    else {
        @($row) | Export-Csv -LiteralPath $Path -NoTypeInformation -Encoding utf8NoBOM -Append
    }
}
