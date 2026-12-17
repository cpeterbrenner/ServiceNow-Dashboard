#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Measure-SnCountDifference' {
    It 'PASSes when both counts are zero' {
        $r = Measure-SnCountDifference -ApiCount 0 -FactCount 0
        $r.DiffPct | Should -Be 0
        $r.Status | Should -Be 'PASS'
    }

    It 'PASSes when difference is within 1%' {
        $r = Measure-SnCountDifference -ApiCount 100 -FactCount 99
        $r.DiffAbs | Should -Be 1
        $r.DiffPct | Should -Be 1
        $r.Status | Should -Be 'PASS'
    }

    It 'FAILs when difference is over 1%' {
        $r = Measure-SnCountDifference -ApiCount 100 -FactCount 98
        $r.DiffPct | Should -Be 2
        $r.Status | Should -Be 'FAIL'
    }

    It 'FAILs when API is zero and Fact is non-zero' {
        $r = Measure-SnCountDifference -ApiCount 0 -FactCount 5
        $r.DiffPct | Should -Be 100
        $r.Status | Should -Be 'FAIL'
    }
}
