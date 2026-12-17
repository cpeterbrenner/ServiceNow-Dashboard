#Requires -Version 7.4
function New-SnDimDate {
    <#
    .SYNOPSIS
        Builds DimDate rows from 13 months back through 1 month ahead.

    .DESCRIPTION
        One row per calendar day with Year, MonthStart, WeekStart (Monday), IsBusinessDay,
        IsHoliday, and BusinessDayIndex (running count of business days; non-business days
        carry forward the prior index).

    .PARAMETER Holidays
        Holiday config rows.

    .PARAMETER Settings
        Settings with TimeZoneId (AsOfUtc converted to Eastern for the window).

    .PARAMETER AsOfUtc
        Anchor for the rolling window (default: now).

    .EXAMPLE
        New-SnDimDate -Holidays $config.Holidays -Settings $config.Settings
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Holidays = @(),

        [Parameter(Mandatory)]
        [pscustomobject]$Settings,

        [Parameter()]
        [datetime]$AsOfUtc = [datetime]::UtcNow
    )

    $tzId = [string]$Settings.TimeZoneId
    $asOfEt = ConvertTo-SnEasternDateTime -UtcDateTime $AsOfUtc -TimeZoneId $tzId
    $start = $asOfEt.Date.AddMonths(-13)
    $end = $asOfEt.Date.AddMonths(1)

    $holidaySet = Get-SnHolidayDateSet -Holidays $Holidays
    $rows = [System.Collections.Generic.List[object]]::new()
    $index = 0
    $day = $start

    while ($day -le $end) {
        $key = $day.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
        $isWeekend = ($day.DayOfWeek -eq [System.DayOfWeek]::Saturday) -or
            ($day.DayOfWeek -eq [System.DayOfWeek]::Sunday)
        $isHoliday = $holidaySet.Contains($key)
        $isBusinessDay = -not $isWeekend -and -not $isHoliday

        if ($isBusinessDay) {
            $index++
        }

        $monthStart = Get-Date -Year $day.Year -Month $day.Month -Day 1
        # WeekStart = Monday of the week containing $day
        $offset = ([int]$day.DayOfWeek + 6) % 7  # Monday=0 ... Sunday=6
        $weekStart = $day.AddDays(-$offset)

        $rows.Add([pscustomobject]@{
                Date             = $key
                Year             = $day.Year
                MonthStart       = Format-SnIsoDate -Value $monthStart
                WeekStart        = Format-SnIsoDate -Value $weekStart
                IsBusinessDay    = [int]$isBusinessDay
                IsHoliday        = [int]$isHoliday
                BusinessDayIndex = $index
            })

        $day = $day.AddDays(1)
    }

    return @($rows)
}
