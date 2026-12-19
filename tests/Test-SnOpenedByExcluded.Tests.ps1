#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Test-SnOpenedByExcluded' {
    It 'matches opened_by.name case-insensitively' {
        $row = [pscustomobject]@{ 'opened_by.name' = 'guest guest'; opened_by = 'abc' }
        Test-SnOpenedByExcluded -Row $row -OpenedByExcludeName 'Guest Guest' | Should -BeTrue
    }

    It 'matches list.do display name stored in opened_by' {
        $row = [pscustomobject]@{ opened_by = 'Guest Guest' }
        Test-SnOpenedByExcluded -Row $row -OpenedByExcludeName 'Guest Guest' | Should -BeTrue
    }

    It 'keeps other openers and blank opener values' {
        $other = [pscustomobject]@{ 'opened_by.name' = 'Example Agent'; opened_by = 'agent1' }
        $blank = [pscustomobject]@{ 'opened_by.name' = ''; opened_by = '' }
        Test-SnOpenedByExcluded -Row $other -OpenedByExcludeName 'Guest Guest' | Should -BeFalse
        Test-SnOpenedByExcluded -Row $blank -OpenedByExcludeName 'Guest Guest' | Should -BeFalse
    }
}

Describe 'New-SnOpenedByExclusionClause' {
    It 'builds opened_by.name inequality clause' {
        New-SnOpenedByExclusionClause -OpenedByExcludeName 'Guest Guest' |
            Should -Be '^opened_by.name!=Guest Guest'
    }

    It 'returns empty when the name is blank' {
        New-SnOpenedByExclusionClause -OpenedByExcludeName '' | Should -Be ''
        New-SnOpenedByExclusionClause | Should -Be ''
    }
}
