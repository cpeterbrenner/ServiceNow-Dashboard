#Requires -Version 7.4
function Save-SnWatermarks {
    <#
    .SYNOPSIS
        Writes watermark timestamps for ticket tables to watermarks.json.

    .PARAMETER Path
        Destination path for watermarks.json.

    .PARAMETER Incident
        Max sys_updated_on for incident (SN UTC string).

    .PARAMETER ReqItem
        Max sys_updated_on for sc_req_item (SN UTC string).

    .EXAMPLE
        Save-SnWatermarks -Path $path -Incident '2026-12-16 12:00:00' -ReqItem '2026-12-16 11:00:00'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path,

        [Parameter()]
        [AllowNull()]
        [string]$Incident,

        [Parameter()]
        [AllowNull()]
        [string]$ReqItem
    )

    $dir = Split-Path -Parent $Path
    if (-not [string]::IsNullOrWhiteSpace($dir) -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }

    $payload = [ordered]@{
        incident      = $Incident
        sc_req_item   = $ReqItem
        UpdatedAtUtc  = [datetime]::UtcNow.ToString('o')
    }

    $json = ($payload | ConvertTo-Json -Depth 5) + [Environment]::NewLine
    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::WriteAllText($Path, $json, $utf8NoBom)
}
