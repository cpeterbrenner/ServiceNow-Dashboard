#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Get-SnReconciliationMonths' {
    It 'returns the last 6 full months excluding the current partial month' {
        $asOf = [datetime]::SpecifyKind([datetime]'2026-12-16 15:30:00', 'Utc')
        $months = @(Get-SnReconciliationMonths -MonthCount 6 -AsOfUtc $asOf)

        $months.Count | Should -Be 6
        $months[0].MonthKey | Should -Be '2026-06'
        $months[0].StartDate | Should -Be '2026-06-01'
        $months[0].EndDateExclusive | Should -Be '2026-07-01'
        $months[-1].MonthKey | Should -Be '2026-11'
        $months[-1].StartDate | Should -Be '2026-11-01'
        $months[-1].EndDateExclusive | Should -Be '2026-12-01'
    }

    It 'handles January AsOf by crossing the year boundary' {
        $asOf = [datetime]::SpecifyKind([datetime]'2027-01-05 00:00:00', 'Utc')
        $months = @(Get-SnReconciliationMonths -MonthCount 2 -AsOfUtc $asOf)
        $months[0].MonthKey | Should -Be '2026-11'
        $months[1].MonthKey | Should -Be '2026-12'
    }
}
