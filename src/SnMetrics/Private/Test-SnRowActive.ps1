#Requires -Version 7.4
function Test-SnRowActive {
    <#
    .SYNOPSIS
        Returns $true when a raw ticket row's active flag is truthy.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [object]$Row
    )

    $activeProp = $Row.PSObject.Properties['active']
    if ($null -eq $activeProp) {
        return $false
    }

    $value = $activeProp.Value
    if ($value -is [bool]) {
        return [bool]$value
    }

    $text = [string]$value
    return $text -in @('true', '1', 'yes')
}
