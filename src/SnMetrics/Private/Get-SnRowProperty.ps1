#Requires -Version 7.4
function Get-SnRowProperty {
    <#
    .SYNOPSIS
        Reads a property from a CSV/API row, including dotted names like company.name.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$Row,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if ($null -eq $Row) {
        return $null
    }

    $prop = $Row.PSObject.Properties[$Name]
    if ($null -eq $prop) {
        return $null
    }

    if ($null -eq $prop.Value) {
        return $null
    }

    return [string]$prop.Value
}
