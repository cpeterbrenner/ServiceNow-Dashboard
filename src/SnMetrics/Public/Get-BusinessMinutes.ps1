#Requires -Version 7.4
function Get-BusinessMinutes {
    <#
    .SYNOPSIS
        Returns business minutes between two UTC timestamps (Mon–Fri, configured hours, Eastern).

    .DESCRIPTION
        Converts StartUtc and EndUtc to Eastern (TimeZoneInfo from settings), then for each
        calendar date in range skips weekends and holidays and adds the overlap with the
        business window (default 08:00–17:00). Returns 0 when end is before start; $null
        when either timestamp is missing. One business day = 540 minutes at default hours.

    .PARAMETER StartUtc
        Interval start (UTC).

    .PARAMETER EndUtc
        Interval end (UTC).

    .PARAMETER Holidays
        Holiday dates (strings yyyy-MM-dd, DateTime, or objects with a Date property).

    .PARAMETER Settings
        Settings object with BusinessDayStart, BusinessDayEnd, and TimeZoneId.

    .EXAMPLE
        Get-BusinessMinutes -StartUtc $opened -EndUtc $resolved -Holidays $config.Holidays -Settings $config.Settings
    #>
    [CmdletBinding()]
    [OutputType([Nullable[double]])]
    param(
        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$StartUtc,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$EndUtc,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Holidays = @(),

        [Parameter(Mandatory)]
        [pscustomobject]$Settings
    )

    if ($null -eq $StartUtc -or $null -eq $EndUtc) {
        return $null
    }

    $startUtcValue = [datetime]$StartUtc
    $endUtcValue = [datetime]$EndUtc
    if ($endUtcValue -lt $startUtcValue) {
        return [double]0
    }

    $tzId = [string]$Settings.TimeZoneId
    if ([string]::IsNullOrWhiteSpace($tzId)) {
        $tzId = 'Eastern Standard Time'
    }

    $startLocal = ConvertTo-SnEasternDateTime -UtcDateTime $startUtcValue -TimeZoneId $tzId
    $endLocal = ConvertTo-SnEasternDateTime -UtcDateTime $endUtcValue -TimeZoneId $tzId

    $startTimeText = [string]$Settings.BusinessDayStart
    $endTimeText = [string]$Settings.BusinessDayEnd
    if ([string]::IsNullOrWhiteSpace($startTimeText)) { $startTimeText = '08:00' }
    if ([string]::IsNullOrWhiteSpace($endTimeText)) { $endTimeText = '17:00' }

    $dayStart = [timespan]::ParseExact($startTimeText, 'hh\:mm', [System.Globalization.CultureInfo]::InvariantCulture)
    $dayEnd = [timespan]::ParseExact($endTimeText, 'hh\:mm', [System.Globalization.CultureInfo]::InvariantCulture)

    $holidaySet = Get-SnHolidayDateSet -Holidays $Holidays
    $total = [double]0
    $day = $startLocal.Date
    $lastDay = $endLocal.Date

    while ($day -le $lastDay) {
        $isWeekend = ($day.DayOfWeek -eq [System.DayOfWeek]::Saturday) -or
            ($day.DayOfWeek -eq [System.DayOfWeek]::Sunday)
        $dayKey = $day.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)

        if (-not $isWeekend -and -not $holidaySet.Contains($dayKey)) {
            $windowStart = $day + $dayStart
            $windowEnd = $day + $dayEnd

            $overlapStart = if ($startLocal -gt $windowStart) { $startLocal } else { $windowStart }
            $overlapEnd = if ($endLocal -lt $windowEnd) { $endLocal } else { $windowEnd }

            if ($overlapEnd -gt $overlapStart) {
                $total += ($overlapEnd - $overlapStart).TotalMinutes
            }
        }

        $day = $day.AddDays(1)
    }

    return [Math]::Round($total, 0, [System.MidpointRounding]::AwayFromZero)
}
