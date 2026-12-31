#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
    $script:Settings = [pscustomobject]@{
        CompanyExcludePrefix   = 'BSI'
        CompanyExcludeContains = @(
            'M.C.F. Equipment'
            'Lenworth Building Services'
            'Nex Industries Supplies'
            'Dock & Door Holding'
            'Mar-Lin Distributing'
            'SDA Sales US'
            'J. H. Enterprises'
            'Pro-Door & Dock Systems'
            'Door Doctor Ottawa'
            'Door Doctor'
        )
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

    It 'excludes company names that start with or contain each additional exclude phrase' {
        $cases = @(
            @{ Starts = 'Lenworth Building Services'; Contains = 'North Lenworth Building Services LLC'; Mixed = 'lenworth building services east' }
            @{ Starts = 'Nex Industries Supplies'; Contains = 'Nex Industries Supplies Warehouse'; Mixed = 'NEX INDUSTRIES SUPPLIES' }
            @{ Starts = 'Dock & Door Holding'; Contains = 'Acme Dock & Door Holding Inc'; Mixed = 'dock & door holding' }
            @{ Starts = 'Mar-Lin Distributing'; Contains = 'Mar-Lin Distributing Co'; Mixed = 'MAR-LIN DISTRIBUTING' }
            @{ Starts = 'SDA Sales US'; Contains = 'SDA Sales US West'; Mixed = 'sda sales us' }
            @{ Starts = 'J. H. Enterprises'; Contains = 'J. H. Enterprises Ltd'; Mixed = 'j. h. enterprises' }
            @{ Starts = 'Pro-Door & Dock Systems'; Contains = 'Acme Pro-Door & Dock Systems Inc'; Mixed = 'pro-door & dock systems' }
            @{ Starts = 'Door Doctor Ottawa'; Contains = 'Acme Door Doctor Ottawa Ltd'; Mixed = 'door doctor ottawa' }
            @{ Starts = 'Door Doctor'; Contains = 'Acme Door Doctor Ltd'; Mixed = 'door doctor toronto' }
        )
        foreach ($case in $cases) {
            Test-SnCompanyExcluded -CompanyName $case.Starts -Settings $script:Settings | Should -BeTrue
            Test-SnCompanyExcluded -CompanyName $case.Contains -Settings $script:Settings | Should -BeTrue
            Test-SnCompanyExcluded -CompanyName $case.Mixed -Settings $script:Settings | Should -BeTrue
        }
    }

    It 'keeps unrelated company names' {
        Test-SnCompanyExcluded -CompanyName 'Acme' -Settings $script:Settings | Should -BeFalse
        Test-SnCompanyExcluded -CompanyName 'Equipment Corp' -Settings $script:Settings | Should -BeFalse
        Test-SnCompanyExcluded -CompanyName 'PDS Sales US' -Settings $script:Settings | Should -BeFalse
        Test-SnCompanyExcluded -CompanyName 'Dock and Door Holding' -Settings $script:Settings | Should -BeFalse
    }
}
