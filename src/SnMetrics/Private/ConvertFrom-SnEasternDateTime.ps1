#Requires -Version 7.4
function ConvertFrom-SnEasternDateTime {
    <#
    .SYNOPSIS
        Converts an Eastern local DateTime to UTC using settings TimeZoneId.
    #>
    [CmdletBinding()]
    [OutputType([datetime])]
    param(
        [Parameter(Mandatory)]
        [datetime]$EasternDateTime,

        [Parameter()]
        [string]$TimeZoneId = 'Eastern Standard Time'
    )

    $local = $EasternDateTime
    if ($local.Kind -eq [System.DateTimeKind]::Utc) {
        throw 'EasternDateTime must be a local/unspecified Eastern clock time, not UTC.'
    }

    $unspecified = [datetime]::SpecifyKind($local, [System.DateTimeKind]::Unspecified)
    $tz = Get-SnTimeZone -TimeZoneId $TimeZoneId
    return [System.TimeZoneInfo]::ConvertTimeToUtc($unspecified, $tz)
}
