#Requires -Version 7.4
function Get-SnMaxSysUpdatedOn {
    <#
    .SYNOPSIS
        Returns the maximum sys_updated_on value among rows as an SN UTC string.

    .PARAMETER InputObject
        Rows that may include sys_updated_on.

    .PARAMETER Current
        Optional existing watermark to include in the max.

    .EXAMPLE
        Get-SnMaxSysUpdatedOn -InputObject $rows -Current $previous
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$InputObject = @(),

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Current
    )

    $best = ConvertFrom-SnDateTime -Value $Current

    foreach ($row in @($InputObject)) {
        if ($null -eq $row) { continue }
        if (-not $row.PSObject.Properties['sys_updated_on']) { continue }
        $ts = ConvertFrom-SnDateTime -Value ([string]$row.sys_updated_on)
        if ($null -eq $ts) { continue }
        if ($null -eq $best -or $ts -gt $best) {
            $best = $ts
        }
    }

    if ($null -eq $best) {
        return $Current
    }

    return (ConvertTo-SnDateTime -Value $best)
}
