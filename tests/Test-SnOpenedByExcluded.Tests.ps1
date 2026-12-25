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

    It 'keeps Guest Guest tickets whose short description contains the keep phrase' {
        $exact = [pscustomobject]@{
            'opened_by.name'  = 'Guest Guest'
            opened_by         = 'Guest Guest'
            short_description = 'bsp new hire equipment request'
        }
        $longer = [pscustomobject]@{
            'opened_by.name'  = 'Guest Guest'
            short_description = 'Request: BSP New Hire Equipment Request - laptop'
        }
        Test-SnOpenedByExcluded -Row $exact -OpenedByExcludeName 'Guest Guest' | Should -BeFalse
        Test-SnOpenedByExcluded -Row $longer -OpenedByExcludeName 'Guest Guest' | Should -BeFalse
    }

    It 'still excludes Guest Guest tickets with a different short description' {
        $row = [pscustomobject]@{
            'opened_by.name'  = 'Guest Guest'
            short_description = 'Laptop request'
        }
        Test-SnOpenedByExcluded -Row $row -OpenedByExcludeName 'Guest Guest' | Should -BeTrue
    }
}

Describe 'Add-SnOpenedByExclusionQuery' {
    It 'adds a second scoped query for the kept short description' {
        $base = 'service_offering.name=Desk^active=true'
        Add-SnOpenedByExclusionQuery -Query $base -OpenedByExcludeName 'Guest Guest' `
            -KeepShortDescription 'BSP New Hire Equipment Request' |
            Should -Be 'service_offering.name=Desk^active=true^opened_by.name!=Guest Guest^NQservice_offering.name=Desk^active=true^opened_by.name=Guest Guest^short_descriptionLIKE%BSP New Hire Equipment Request%'
    }

    It 'returns the base query when the opener name is blank' {
        Add-SnOpenedByExclusionQuery -Query 'active=true' -OpenedByExcludeName '' |
            Should -Be 'active=true'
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
