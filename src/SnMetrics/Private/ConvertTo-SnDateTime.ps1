#Requires -Version 7.4
function ConvertTo-SnDateTime {
    <#
    .SYNOPSIS
        Formats a DateTime as a ServiceNow UTC timestamp string.
    .DESCRIPTION
        Returns 'yyyy-MM-dd HH:mm:ss' using InvariantCulture. Input is converted to UTC.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [datetime]$Value
    )

    $utc = $Value.ToUniversalTime()
    return $utc.ToString('yyyy-MM-dd HH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
}
