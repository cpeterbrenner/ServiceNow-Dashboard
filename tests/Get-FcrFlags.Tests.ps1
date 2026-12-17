#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
    $script:Config = Get-SnConfig -ConfigRoot (Join-Path $repoRoot 'config')
    $script:Settings = $script:Config.Settings

    function ConvertTo-UtcFromEastern {
        param([string]$LocalText)
        $tz = [TimeZoneInfo]::FindSystemTimeZoneById('Eastern Standard Time')
        $local = [datetime]::ParseExact($LocalText, 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
        return [TimeZoneInfo]::ConvertTimeToUtc([datetime]::SpecifyKind($local, 'Unspecified'), $tz)
    }
}

Describe 'Get-FcrFlags' {
    It 'marks a qualifying live-channel incident as IsFCR' {
        $opened = ConvertTo-UtcFromEastern '2026-06-02 09:00:00'
        $resolved = ConvertTo-UtcFromEastern '2026-06-02 09:20:00'
        $r = Get-FcrFlags -TicketType Incident -IsLiveChannel 1 -IsResolved 1 `
            -ReassignmentCount 0 -ReopenCount 0 `
            -OpenedByKey 'aaa' -ResolvedByKey 'aaa' `
            -OpenedAtUtc $opened -ResolvedAtUtc $resolved `
            -Holidays $script:Config.Holidays -Settings $script:Settings

        $r.FCREligible | Should -Be 1
        $r.IsFCR | Should -Be 1
    }

    It 'is not eligible for email channel or requests' {
        $r1 = Get-FcrFlags -TicketType Incident -IsLiveChannel 0 -IsResolved 1 `
            -OpenedByKey 'a' -ResolvedByKey 'a' -Settings $script:Settings
        $r1.FCREligible | Should -Be 0
        $r1.IsFCR | Should -Be 0

        $r2 = Get-FcrFlags -TicketType Request -IsLiveChannel 1 -IsResolved 1 `
            -OpenedByKey 'a' -ResolvedByKey 'a' -Settings $script:Settings
        $r2.FCREligible | Should -Be 0
    }

    It 'rejects reassignment, reopen, different agent, or over window' {
        $opened = ConvertTo-UtcFromEastern '2026-06-02 09:00:00'
        $resolved = ConvertTo-UtcFromEastern '2026-06-02 10:00:00'  # 60 > 30 window

        $base = @{
            TicketType      = 'Incident'
            IsLiveChannel   = 1
            IsResolved      = 1
            OpenedAtUtc     = $opened
            ResolvedAtUtc   = $resolved
            Holidays        = $script:Config.Holidays
            Settings        = $script:Settings
        }

        (Get-FcrFlags @base -ReassignmentCount 1 -ReopenCount 0 -OpenedByKey 'a' -ResolvedByKey 'a').IsFCR |
            Should -Be 0
        (Get-FcrFlags @base -ReassignmentCount 0 -ReopenCount 1 -OpenedByKey 'a' -ResolvedByKey 'a').IsFCR |
            Should -Be 0
        (Get-FcrFlags @base -ReassignmentCount 0 -ReopenCount 0 -OpenedByKey 'a' -ResolvedByKey 'b').IsFCR |
            Should -Be 0
        (Get-FcrFlags @base -ReassignmentCount 0 -ReopenCount 0 -OpenedByKey 'a' -ResolvedByKey 'a').IsFCR |
            Should -Be 0
    }
}
