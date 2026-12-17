#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force

    $script:Settings = [pscustomobject]@{
        BusinessDayStart = '08:00'
        BusinessDayEnd   = '17:00'
        TimeZoneId       = 'Eastern Standard Time'
    }

    function ConvertTo-UtcFromEastern {
        param([string]$LocalText)
        $tz = [TimeZoneInfo]::FindSystemTimeZoneById('Eastern Standard Time')
        $local = [datetime]::ParseExact($LocalText, 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
        $local = [datetime]::SpecifyKind($local, 'Unspecified')
        return [TimeZoneInfo]::ConvertTimeToUtc($local, $tz)
    }
}

Describe 'Get-CalendarMinutes' {
    It 'returns null when either input is null' {
        Get-CalendarMinutes -StartUtc $null -EndUtc ([datetime]::UtcNow) | Should -Be $null
        Get-CalendarMinutes -StartUtc ([datetime]::UtcNow) -EndUtc $null | Should -Be $null
    }

    It 'returns 0 when end is before start' {
        $start = [datetime]::Parse('2026-06-01T12:00:00Z').ToUniversalTime()
        $end = [datetime]::Parse('2026-06-01T11:00:00Z').ToUniversalTime()
        Get-CalendarMinutes -StartUtc $start -EndUtc $end | Should -Be 0
    }

    It 'returns elapsed calendar minutes' {
        $start = [datetime]::Parse('2026-06-01T12:00:00Z').ToUniversalTime()
        $end = [datetime]::Parse('2026-06-01T13:30:00Z').ToUniversalTime()
        Get-CalendarMinutes -StartUtc $start -EndUtc $end | Should -Be 90
    }
}

Describe 'Get-BusinessMinutes' {
    It 'returns null when either input is null' {
        Get-BusinessMinutes -StartUtc $null -EndUtc ([datetime]::UtcNow) -Settings $script:Settings |
            Should -Be $null
    }

    It 'returns 0 when end is before start' {
        $start = ConvertTo-UtcFromEastern '2026-06-02 10:00:00'
        $end = ConvertTo-UtcFromEastern '2026-06-02 09:00:00'
        Get-BusinessMinutes -StartUtc $start -EndUtc $end -Settings $script:Settings | Should -Be 0
    }

    It 'counts same day inside hours' {
        $start = ConvertTo-UtcFromEastern '2026-06-02 09:00:00'  # Tuesday
        $end = ConvertTo-UtcFromEastern '2026-06-02 11:00:00'
        Get-BusinessMinutes -StartUtc $start -EndUtc $end -Settings $script:Settings | Should -Be 120
    }

    It 'clips start before 08:00' {
        $start = ConvertTo-UtcFromEastern '2026-06-02 07:00:00'
        $end = ConvertTo-UtcFromEastern '2026-06-02 09:00:00'
        Get-BusinessMinutes -StartUtc $start -EndUtc $end -Settings $script:Settings | Should -Be 60
    }

    It 'clips end after 17:00' {
        $start = ConvertTo-UtcFromEastern '2026-06-02 16:00:00'
        $end = ConvertTo-UtcFromEastern '2026-06-02 18:00:00'
        Get-BusinessMinutes -StartUtc $start -EndUtc $end -Settings $script:Settings | Should -Be 60
    }

    It 'handles overnight spanning two business days' {
        $start = ConvertTo-UtcFromEastern '2026-06-02 16:00:00'  # Tue 4pm
        $end = ConvertTo-UtcFromEastern '2026-06-03 10:00:00'    # Wed 10am
        # Tue 16-17 = 60; Wed 08-10 = 120 → 180
        Get-BusinessMinutes -StartUtc $start -EndUtc $end -Settings $script:Settings | Should -Be 180
    }

    It 'skips a weekend' {
        $start = ConvertTo-UtcFromEastern '2026-06-05 16:00:00'  # Friday 4pm
        $end = ConvertTo-UtcFromEastern '2026-06-08 09:00:00'    # Monday 9am
        # Fri 60 + Mon 60 = 120
        Get-BusinessMinutes -StartUtc $start -EndUtc $end -Settings $script:Settings | Should -Be 120
    }

    It 'skips a holiday' {
        $start = ConvertTo-UtcFromEastern '2026-07-02 16:00:00'  # Thu before Jul 3 observed
        $end = ConvertTo-UtcFromEastern '2026-07-06 09:00:00'    # Mon
        $holidays = @([pscustomobject]@{ Date = '2026-07-03'; Name = 'Independence Day (observed)' })
        # Thu 60; Fri holiday 0; weekend 0; Mon 60 = 120
        Get-BusinessMinutes -StartUtc $start -EndUtc $end -Holidays $holidays -Settings $script:Settings |
            Should -Be 120
    }

    It 'counts a full business day across spring DST 2026-03-08 as 540' {
        # Spring forward Sunday 2026-03-08; Monday 2026-03-09 is a normal EDT day.
        # Use the DST transition Sunday itself: business hours still 08:00–17:00 local = 540.
        $start = ConvertTo-UtcFromEastern '2026-03-09 08:00:00'  # Monday after spring forward
        $end = ConvertTo-UtcFromEastern '2026-03-09 17:00:00'
        Get-BusinessMinutes -StartUtc $start -EndUtc $end -Settings $script:Settings | Should -Be 540

        # Interval crossing the 2026-03-08 02:00→03:00 spring-forward instant (Sat night → Sun morning)
        # should still convert via TimeZoneInfo without throwing; Sun is weekend → 0 business minutes.
        $crossStart = [datetime]::Parse('2026-03-08T06:30:00Z').ToUniversalTime()  # 01:30 EST
        $crossEnd = [datetime]::Parse('2026-03-08T07:30:00Z').ToUniversalTime()    # 03:30 EDT
        Get-BusinessMinutes -StartUtc $crossStart -EndUtc $crossEnd -Settings $script:Settings | Should -Be 0
    }

    It 'counts a full business day across fall DST 2026-11-01 as 540' {
        # Fall back Sunday 2026-11-01; Monday 2026-11-02 is EST.
        $start = ConvertTo-UtcFromEastern '2026-11-02 08:00:00'
        $end = ConvertTo-UtcFromEastern '2026-11-02 17:00:00'
        Get-BusinessMinutes -StartUtc $start -EndUtc $end -Settings $script:Settings | Should -Be 540

        # Cross the 2026-11-01 02:00→01:00 fall-back instant (weekend → 0 business minutes).
        $crossStart = [datetime]::Parse('2026-11-01T05:30:00Z').ToUniversalTime()  # 01:30 EDT
        $crossEnd = [datetime]::Parse('2026-11-01T06:30:00Z').ToUniversalTime()    # 01:30 EST (second)
        Get-BusinessMinutes -StartUtc $crossStart -EndUtc $crossEnd -Settings $script:Settings | Should -Be 0
    }
}
