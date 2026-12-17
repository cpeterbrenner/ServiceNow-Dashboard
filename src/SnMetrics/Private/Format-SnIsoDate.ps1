#Requires -Version 7.4
function Format-SnIsoDate {
    <#
    .SYNOPSIS
        Formats a DateTime as yyyy-MM-dd (invariant).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$Value
    )

    if ($null -eq $Value) {
        return $null
    }

    return ([datetime]$Value).ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
}

function Format-SnIsoDateTime {
    <#
    .SYNOPSIS
        Formats a DateTime as yyyy-MM-ddTHH:mm:ss (invariant, no offset).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$Value
    )

    if ($null -eq $Value) {
        return $null
    }

    return ([datetime]$Value).ToString('yyyy-MM-ddTHH:mm:ss', [System.Globalization.CultureInfo]::InvariantCulture)
}
