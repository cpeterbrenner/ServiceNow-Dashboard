#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
    $script:Config = Get-SnConfig -ConfigRoot (Join-Path $repoRoot 'config')
    $script:Settings = $script:Config.Settings
    $script:Targets = $script:Config.Targets
    $script:Holidays = $script:Config.Holidays

    function ConvertTo-UtcFromEastern {
        param([string]$LocalText)
        $tz = [TimeZoneInfo]::FindSystemTimeZoneById('Eastern Standard Time')
        $local = [datetime]::ParseExact($LocalText, 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
        return [TimeZoneInfo]::ConvertTimeToUtc([datetime]::SpecifyKind($local, 'Unspecified'), $tz)
    }
}

Describe 'Get-TargetResult' {
    It 'marks resolved within target as MetResolve = 1' {
        $opened = ConvertTo-UtcFromEastern '2026-06-02 09:00:00'
        $ended = ConvertTo-UtcFromEastern '2026-06-02 10:00:00'  # 60 business minutes; P2 resolve target 480
        $fr = ConvertTo-UtcFromEastern '2026-06-02 09:10:00'

        $r = Get-TargetResult -TicketType Incident -Priority 2 -OpenedAtUtc $opened `
            -FirstResponseAtUtc $fr -EndAtUtc $ended -IsResolved 1 -IsOpen 0 `
            -Targets $script:Targets -Holidays $script:Holidays -Settings $script:Settings

        $r.MetResolve | Should -Be 1
        $r.MetResponse | Should -Be 1
        $r.ResolveMin | Should -Be 60
        $r.ResponseMin | Should -Be 10
    }

    It 'marks resolved over target as MetResolve = 0' {
        $opened = ConvertTo-UtcFromEastern '2026-06-01 08:00:00'  # Mon
        $ended = ConvertTo-UtcFromEastern '2026-06-02 12:00:00'   # Tue noon = 540+240 = 780 > P1 240
        $r = Get-TargetResult -TicketType Incident -Priority 1 -OpenedAtUtc $opened `
            -EndAtUtc $ended -IsResolved 1 -IsOpen 0 `
            -Targets $script:Targets -Holidays $script:Holidays -Settings $script:Settings

        $r.MetResolve | Should -Be 0
        $r.ResolveMin | Should -BeGreaterThan 240
    }

    It 'leaves MetResolve blank for open tickets still within target' {
        $opened = ConvertTo-UtcFromEastern '2026-06-02 09:00:00'
        $asOf = ConvertTo-UtcFromEastern '2026-06-02 10:00:00'
        $r = Get-TargetResult -TicketType Incident -Priority 2 -OpenedAtUtc $opened `
            -IsResolved 0 -IsOpen 1 -AsOfUtc $asOf `
            -Targets $script:Targets -Holidays $script:Holidays -Settings $script:Settings

        $r.MetResolve | Should -Be $null
        $r.ResolveVsTargetPct | Should -BeGreaterThan 0
    }

    It 'sets MetResolve = 0 for open tickets past target' {
        $opened = ConvertTo-UtcFromEastern '2026-06-01 08:00:00'
        $asOf = ConvertTo-UtcFromEastern '2026-06-02 12:00:00'
        $r = Get-TargetResult -TicketType Incident -Priority 1 -OpenedAtUtc $opened `
            -IsResolved 0 -IsOpen 1 -AsOfUtc $asOf `
            -Targets $script:Targets -Holidays $script:Holidays -Settings $script:Settings

        $r.MetResolve | Should -Be 0
    }
}
