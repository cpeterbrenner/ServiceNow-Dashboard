#Requires -Version 7.4
function ConvertTo-SnPriority {
    <#
    .SYNOPSIS
        Normalizes a ServiceNow priority value to an integer 1-5.

    .DESCRIPTION
        Accepts Table API integers ("3") and list.do display labels ("3 - Moderate",
        "4 - Low"). Returns $null when the value cannot be mapped to 1-5.

    .PARAMETER Value
        Raw priority from a ticket row.

    .EXAMPLE
        ConvertTo-SnPriority -Value '4 - Low'
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [object]$Value
    )

    if ($null -eq $Value) {
        return
    }

    $text = [string]$Value
    if ([string]::IsNullOrWhiteSpace($text)) {
        return
    }

    $text = $text.Trim()
    $priority = 0
    if ([int]::TryParse($text, [ref]$priority) -and $priority -ge 1 -and $priority -le 5) {
        return $priority
    }

    $match = [regex]::Match($text, '^\s*([1-5])\b')
    if ($match.Success) {
        return [int]$match.Groups[1].Value
    }
}
