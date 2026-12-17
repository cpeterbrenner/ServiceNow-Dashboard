#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'ConvertTo-SnPriority' {
    It 'parses Table API integers' {
        ConvertTo-SnPriority -Value '1' | Should -Be 1
        ConvertTo-SnPriority -Value '5' | Should -Be 5
        ConvertTo-SnPriority -Value 3 | Should -Be 3
    }

    It 'parses list.do display labels' {
        ConvertTo-SnPriority -Value '4 - Low' | Should -Be 4
        ConvertTo-SnPriority -Value '3 - Moderate' | Should -Be 3
        ConvertTo-SnPriority -Value '3 - Medium' | Should -Be 3
        ConvertTo-SnPriority -Value '2 - High' | Should -Be 2
        ConvertTo-SnPriority -Value '1 - Critical' | Should -Be 1
    }

    It 'returns null for blank or out-of-range values' {
        ConvertTo-SnPriority -Value $null | Should -Be $null
        ConvertTo-SnPriority -Value '' | Should -Be $null
        ConvertTo-SnPriority -Value 'Low' | Should -Be $null
        ConvertTo-SnPriority -Value '0' | Should -Be $null
        ConvertTo-SnPriority -Value '6 - Planning' | Should -Be $null
    }
}
