#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
    $script:Settings = [pscustomobject]@{
        CompanyExcludePrefix   = 'BSI'
        CompanyExcludeContains = @('M.C.F. Equipment')
    }
}

Describe 'Test-SnCompanyExcluded' {
    It 'keeps an empty company name' {
        Test-SnCompanyExcluded -CompanyName '' -Settings $script:Settings | Should -BeFalse
        Test-SnCompanyExcluded -CompanyName $null -Settings $script:Settings | Should -BeFalse
    }

    It 'excludes company names that start with BSI' {
        Test-SnCompanyExcluded -CompanyName 'BSI Holdings' -Settings $script:Settings | Should -BeTrue
        Test-SnCompanyExcluded -CompanyName 'bsi turkey' -Settings $script:Settings | Should -BeTrue
    }

    It 'excludes company names that start with or contain M.C.F. Equipment' {
        Test-SnCompanyExcluded -CompanyName 'M.C.F. Equipment' -Settings $script:Settings | Should -BeTrue
        Test-SnCompanyExcluded -CompanyName 'North M.C.F. Equipment LLC' -Settings $script:Settings | Should -BeTrue
        Test-SnCompanyExcluded -CompanyName 'm.c.f. equipment rental' -Settings $script:Settings | Should -BeTrue
    }

    It 'keeps unrelated company names' {
        Test-SnCompanyExcluded -CompanyName 'Acme' -Settings $script:Settings | Should -BeFalse
        Test-SnCompanyExcluded -CompanyName 'Equipment Corp' -Settings $script:Settings | Should -BeFalse
    }
}
