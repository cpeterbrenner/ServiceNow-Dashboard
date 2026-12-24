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

    It 'excludes company.name rows that contain M.C.F. Equipment and keeps empty company' {
        Mock Invoke-SnListDoCsvExport -ModuleName SnMetrics -MockWith {
            param($Fields)
            $Fields | Should -Be 'sys_id,company.name'
            @(
                [pscustomobject]@{ sys_id = 'a'; 'company.name' = 'Acme' }
                [pscustomobject]@{ sys_id = 'b'; 'company.name' = 'M.C.F. Equipment' }
                [pscustomobject]@{ sys_id = 'c'; 'company.name' = 'North M.C.F. Equipment LLC' }
                [pscustomobject]@{ sys_id = 'd'; 'company.name' = '' }
            )
        }

        $n = Get-SnListDoCount -InstanceUrl 'https://example.service-now.com' `
            -Table incident -Query 'active=true' `
            -DestinationPath (Join-Path ([System.IO.Path]::GetTempPath()) 'sn-count-mcf.csv') `
            -ProfileDirectory 'C:\fake\profile' `
            -CompanyExcludePrefix 'BSI' `
            -CompanyExcludeContains @('M.C.F. Equipment')

        $n | Should -Be 2
    }

    It 'excludes company.name rows that contain Dock & Door Holding and keeps PDS Sales US' {
        Mock Invoke-SnListDoCsvExport -ModuleName SnMetrics -MockWith {
            param($Fields)
            $Fields | Should -Be 'sys_id,company.name'
            @(
                [pscustomobject]@{ sys_id = 'a'; 'company.name' = 'Dock & Door Holding' }
                [pscustomobject]@{ sys_id = 'b'; 'company.name' = 'PDS Sales US' }
                [pscustomobject]@{ sys_id = 'c'; 'company.name' = '' }
            )
        }

        $n = Get-SnListDoCount -InstanceUrl 'https://example.service-now.com' `
            -Table incident -Query 'active=true' `
            -DestinationPath (Join-Path ([System.IO.Path]::GetTempPath()) 'sn-count-dock.csv') `
            -ProfileDirectory 'C:\fake\profile' `
            -CompanyExcludePrefix 'BSI' `
            -CompanyExcludeContains @('Dock & Door Holding', 'SDA Sales US')

        $n | Should -Be 2
    }

    It 'excludes opener rows matching OpenedByExcludeName' {
        Mock Invoke-SnListDoCsvExport -ModuleName SnMetrics -MockWith {
            param($Fields)
            $Fields | Should -Be 'sys_id,opened_by,opened_by.name,short_description'
            @(
                [pscustomobject]@{ sys_id = 'a'; opened_by = 'Agent One'; 'opened_by.name' = 'Agent One'; short_description = 'VPN' }
                [pscustomobject]@{ sys_id = 'b'; opened_by = 'Guest Guest'; 'opened_by.name' = 'Guest Guest'; short_description = 'Laptop' }
                [pscustomobject]@{ sys_id = 'c'; opened_by = 'Agent Two'; 'opened_by.name' = 'Agent Two'; short_description = 'VPN' }
                [pscustomobject]@{ sys_id = 'd'; opened_by = 'Guest Guest'; 'opened_by.name' = 'Guest Guest'; short_description = 'Need BSP New Hire Equipment Request' }
            )
        }

        $n = Get-SnListDoCount -InstanceUrl 'https://example.service-now.com' `
            -Table incident -Query 'active=true' `
            -DestinationPath (Join-Path ([System.IO.Path]::GetTempPath()) 'sn-count-guest.csv') `
            -ProfileDirectory 'C:\fake\profile' `
            -OpenedByExcludeName 'Guest Guest'

        $n | Should -Be 3
    }
}
