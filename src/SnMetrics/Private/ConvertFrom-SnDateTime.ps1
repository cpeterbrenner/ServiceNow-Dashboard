#Requires -Version 7.4
function ConvertFrom-SnDateTime {
    <#
    .SYNOPSIS
        Parses a ServiceNow UTC timestamp string to DateTimeOffset (UTC).
    .DESCRIPTION
        Expects 'yyyy-MM-dd HH:mm:ss' (InvariantCulture, UTC). Returns $null when
        blank or unparsable.
    #>
    [CmdletBinding()]
    [OutputType([Nullable[datetime]])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Value
    )

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    $styles = [System.Globalization.DateTimeStyles]::AssumeUniversal -bor
        [System.Globalization.DateTimeStyles]::AdjustToUniversal
    $parsed = [datetime]::MinValue
    if ([datetime]::TryParseExact(
            $Value.Trim(),
            'yyyy-MM-dd HH:mm:ss',
            [System.Globalization.CultureInfo]::InvariantCulture,
            $styles,
            [ref]$parsed
        )) {
        return $parsed
    }

    return $null
}
