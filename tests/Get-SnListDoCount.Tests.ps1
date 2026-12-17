#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Get-SnListDoCount' {
    It 'returns the row count from Invoke-SnListDoCsvExport' {
        Mock Invoke-SnListDoCsvExport -ModuleName SnMetrics -MockWith {
            @(
                [pscustomobject]@{ sys_id = 'a' }
                [pscustomobject]@{ sys_id = 'b' }
                [pscustomobject]@{ sys_id = 'c' }
            )
        }

        $n = Get-SnListDoCount -InstanceUrl 'https://example.service-now.com' `
            -Table incident -Query 'active=true' `
            -DestinationPath (Join-Path ([System.IO.Path]::GetTempPath()) 'sn-count.csv') `
            -ProfileDirectory 'C:\fake\profile'

        $n | Should -Be 3
        Should -Invoke Invoke-SnListDoCsvExport -ModuleName SnMetrics -Times 1
    }

    It 'excludes company.name rows matching CompanyExcludePrefix and keeps empty company' {
        Mock Invoke-SnListDoCsvExport -ModuleName SnMetrics -MockWith {
            param($Fields)
            $Fields | Should -Be 'sys_id,company.name'
            @(
                [pscustomobject]@{ sys_id = 'a'; 'company.name' = 'Acme' }
                [pscustomobject]@{ sys_id = 'b'; 'company.name' = 'BSI DB NA SEDD' }
                [pscustomobject]@{ sys_id = 'c'; 'company.name' = 'bsi turkey' }
                [pscustomobject]@{ sys_id = 'd'; 'company.name' = '' }
                [pscustomobject]@{ sys_id = 'e'; 'company.name' = 'PDS Sales US' }
            )
        }

        $n = Get-SnListDoCount -InstanceUrl 'https://example.service-now.com' `
            -Table incident -Query 'active=true' `
            -DestinationPath (Join-Path ([System.IO.Path]::GetTempPath()) 'sn-count-bsi.csv') `
            -ProfileDirectory 'C:\fake\profile' `
            -CompanyExcludePrefix 'BSI'

        $n | Should -Be 3
    }
}
