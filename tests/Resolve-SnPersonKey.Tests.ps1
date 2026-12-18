#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Resolve-SnPersonKey' {
    BeforeAll {
        $script:Map = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
        $script:Map['Billy Staton'] = 'd05723b4330f3ad05a8605a9ed5c7b6f'
        $script:Map['bistat'] = 'd05723b4330f3ad05a8605a9ed5c7b6f'
        $script:Map['Jor-El Taylor'] = 'e1de84374f309e004c1fc9318110c781'
    }

    It 'returns null for blank' {
        Resolve-SnPersonKey -Value '' -PersonToSysId $script:Map | Should -BeNullOrEmpty
        Resolve-SnPersonKey -Value $null -PersonToSysId $script:Map | Should -BeNullOrEmpty
    }

    It 'passes through a 32-char hex sys_id' {
        $id = 'd05723b4330f3ad05a8605a9ed5c7b6f'
        Resolve-SnPersonKey -Value $id -PersonToSysId $script:Map | Should -Be $id
    }

    It 'maps display name to sys_id (case-insensitive)' {
        Resolve-SnPersonKey -Value 'billy staton' -PersonToSysId $script:Map |
            Should -Be 'd05723b4330f3ad05a8605a9ed5c7b6f'
    }

    It 'maps user_name to sys_id' {
        Resolve-SnPersonKey -Value 'bistat' -PersonToSysId $script:Map |
            Should -Be 'd05723b4330f3ad05a8605a9ed5c7b6f'
    }

    It 'strips (inactive) before name lookup' {
        Resolve-SnPersonKey -Value 'Jor-El Taylor (inactive)' -PersonToSysId $script:Map |
            Should -Be 'e1de84374f309e004c1fc9318110c781'
    }

    It 'returns original text when unmapped' {
        Resolve-SnPersonKey -Value 'Jennifer Basden' -PersonToSysId $script:Map |
            Should -Be 'Jennifer Basden'
    }
}
