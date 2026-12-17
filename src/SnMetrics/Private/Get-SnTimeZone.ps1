#Requires -Version 7.4
function Get-SnTimeZone {
    <#
    .SYNOPSIS
        Resolves a TimeZoneInfo from settings, with Linux-friendly fallback.
    #>
    [CmdletBinding()]
    [OutputType([System.TimeZoneInfo])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$TimeZoneId = 'Eastern Standard Time'
    )

    if ([string]::IsNullOrWhiteSpace($TimeZoneId)) {
        $TimeZoneId = 'Eastern Standard Time'
    }

    try {
        return [System.TimeZoneInfo]::FindSystemTimeZoneById($TimeZoneId)
    }
    catch {
        if ($TimeZoneId -eq 'Eastern Standard Time') {
            return [System.TimeZoneInfo]::FindSystemTimeZoneById('America/New_York')
        }
        throw
    }
}
