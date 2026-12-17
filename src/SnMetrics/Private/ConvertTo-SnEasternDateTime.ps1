#Requires -Version 7.4
function ConvertTo-SnEasternDateTime {
    <#
    .SYNOPSIS
        Converts a UTC DateTime to Eastern local DateTime using settings TimeZoneId.
    #>
    [CmdletBinding()]
    [OutputType([datetime])]
    param(
        [Parameter(Mandatory)]
        [datetime]$UtcDateTime,

        [Parameter()]
        [string]$TimeZoneId = 'Eastern Standard Time'
    )

    $utc = $UtcDateTime
    if ($utc.Kind -eq [System.DateTimeKind]::Unspecified) {
        $utc = [datetime]::SpecifyKind($utc, [System.DateTimeKind]::Utc)
    }
    elseif ($utc.Kind -eq [System.DateTimeKind]::Local) {
        $utc = $utc.ToUniversalTime()
    }

    $tz = Get-SnTimeZone -TimeZoneId $TimeZoneId
    return [System.TimeZoneInfo]::ConvertTimeFromUtc($utc, $tz)
}
