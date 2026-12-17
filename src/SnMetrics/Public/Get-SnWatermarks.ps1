#Requires -Version 7.4
function Get-SnWatermarks {
    <#
    .SYNOPSIS
        Reads data/state/watermarks.json or returns an empty watermark object.

    .PARAMETER Path
        Full path to watermarks.json.

    .EXAMPLE
        Get-SnWatermarks -Path ./data/state/watermarks.json
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return [pscustomobject]@{
            incident    = $null
            sc_req_item = $null
        }
    }

    $raw = Get-Content -LiteralPath $Path -Raw -Encoding utf8
    if ([string]::IsNullOrWhiteSpace($raw)) {
        return [pscustomobject]@{
            incident    = $null
            sc_req_item = $null
        }
    }

    $obj = $raw | ConvertFrom-Json
    if ($null -eq $obj.PSObject.Properties['incident']) {
        $obj | Add-Member -NotePropertyName incident -NotePropertyValue $null
    }
    if ($null -eq $obj.PSObject.Properties['sc_req_item']) {
        $obj | Add-Member -NotePropertyName sc_req_item -NotePropertyValue $null
    }
    return $obj
}
