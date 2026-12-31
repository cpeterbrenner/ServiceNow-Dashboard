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
        ServiceOfferingName    = 'AAES North American IT Workspace'
    }
}

Describe 'Select-SnInScopeTickets' {
    It 'keeps empty company and matching offering; drops BSI and wrong offering' {
        $rows = @(
            [pscustomobject]@{
                sys_id                  = '1'
                'company.name'          = ''
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = '2'
                'company.name'          = 'BSI Holdings'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = '3'
                'company.name'          = 'Acme'
                'service_offering.name' = 'Other Offering'
            }
            [pscustomobject]@{
                sys_id                  = '4'
                'company.name'          = 'Acme'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
        )

        $result = Select-SnInScopeTickets -Tickets $rows -Settings $script:Settings
        $result.Tickets.Count | Should -Be 2
        $result.DroppedBsiCount | Should -Be 1
        $result.DroppedOfferingCount | Should -Be 1
        $result.Tickets.sys_id | Should -Contain '1'
        $result.Tickets.sys_id | Should -Contain '4'
    }

    It 'drops company names that start with or contain M.C.F. Equipment' {
        $rows = @(
            [pscustomobject]@{
                sys_id                  = 'starts'
                'company.name'          = 'M.C.F. Equipment'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'contains'
                'company.name'          = 'North M.C.F. Equipment LLC'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'case'
                'company.name'          = 'm.c.f. equipment rental'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'keep'
                'company.name'          = 'Acme'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
        )

        $result = Select-SnInScopeTickets -Tickets $rows -Settings $script:Settings
        $result.Tickets.Count | Should -Be 1
        $result.DroppedBsiCount | Should -Be 3
        $result.Tickets.sys_id | Should -Be @('keep')
    }

    It 'drops company names that start with or contain SDA Sales US or Dock & Door Holding' {
        $rows = @(
            [pscustomobject]@{
                sys_id                  = 'sda'
                'company.name'          = 'SDA Sales US'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'dock'
                'company.name'          = 'Acme Dock & Door Holding'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'keep-pds'
                'company.name'          = 'PDS Sales US'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
        )

        $result = Select-SnInScopeTickets -Tickets $rows -Settings $script:Settings
        $result.Tickets.Count | Should -Be 1
        $result.DroppedBsiCount | Should -Be 2
        $result.Tickets.sys_id | Should -Be @('keep-pds')
    }

    It 'drops company names that start with or contain Pro-Door & Dock Systems' {
        $rows = @(
            [pscustomobject]@{
                sys_id                  = 'starts'
                'company.name'          = 'Pro-Door & Dock Systems'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'contains'
                'company.name'          = 'Acme pro-door & dock systems Inc'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'keep'
                'company.name'          = 'Pro-Door Systems'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
        )

        $result = Select-SnInScopeTickets -Tickets $rows -Settings $script:Settings
        $result.Tickets.Count | Should -Be 1
        $result.DroppedBsiCount | Should -Be 2
        $result.Tickets.sys_id | Should -Be @('keep')
    }

    It 'drops company names that start with or contain Door Doctor Ottawa' {
        $rows = @(
            [pscustomobject]@{
                sys_id                  = 'starts'
                'company.name'          = 'Door Doctor Ottawa'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'contains'
                'company.name'          = 'Acme door doctor ottawa Ltd'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'keep'
                'company.name'          = 'Doctor Ottawa'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
        )

        $result = Select-SnInScopeTickets -Tickets $rows -Settings $script:Settings
        $result.Tickets.Count | Should -Be 1
        $result.DroppedBsiCount | Should -Be 2
        $result.Tickets.sys_id | Should -Be @('keep')
    }

    It 'drops company names that start with or contain Door Doctor' {
        $rows = @(
            [pscustomobject]@{
                sys_id                  = 'starts'
                'company.name'          = 'Door Doctor'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'contains'
                'company.name'          = 'Acme door doctor Ltd'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'toronto'
                'company.name'          = 'Door Doctor Toronto'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
            [pscustomobject]@{
                sys_id                  = 'keep'
                'company.name'          = 'Doctor Door'
                'service_offering.name' = 'AAES North American IT Workspace'
            }
        )

        $result = Select-SnInScopeTickets -Tickets $rows -Settings $script:Settings
        $result.Tickets.Count | Should -Be 1
        $result.DroppedBsiCount | Should -Be 3
        $result.Tickets.sys_id | Should -Be @('keep')
    }

    It 'drops tickets opened by Guest Guest' {
        $rows = @(
            [pscustomobject]@{
                sys_id                  = 'keep'
                'company.name'          = 'Acme'
                'service_offering.name' = 'AAES North American IT Workspace'
                'opened_by.name'        = 'Example Agent'
                opened_by               = 'agent1'
            }
            [pscustomobject]@{
                sys_id                  = 'guest'
                'company.name'          = 'Acme'
                'service_offering.name' = 'AAES North American IT Workspace'
                'opened_by.name'        = 'Guest Guest'
                opened_by               = 'Guest Guest'
            }
        )

        $result = Select-SnInScopeTickets -Tickets $rows -Settings $script:Settings
        $result.Tickets.Count | Should -Be 1
        $result.DroppedOpenedByCount | Should -Be 1
        $result.Tickets.sys_id | Should -Be @('keep')
    }

    It 'keeps Guest Guest tickets whose short description contains BSP New Hire Equipment Request' {
        $rows = @(
            [pscustomobject]@{
                sys_id                  = 'bsp'
                'company.name'          = 'Acme'
                'service_offering.name' = 'AAES North American IT Workspace'
                'opened_by.name'        = 'Guest Guest'
                opened_by               = 'Guest Guest'
                short_description       = 'Please process BSP New Hire Equipment Request today'
            }
            [pscustomobject]@{
                sys_id                  = 'guest'
                'company.name'          = 'Acme'
                'service_offering.name' = 'AAES North American IT Workspace'
                'opened_by.name'        = 'Guest Guest'
                opened_by               = 'Guest Guest'
                short_description       = 'Other request'
            }
        )

        $result = Select-SnInScopeTickets -Tickets $rows -Settings $script:Settings
        $result.Tickets.Count | Should -Be 1
        $result.DroppedOpenedByCount | Should -Be 1
        $result.Tickets.sys_id | Should -Be @('bsp')
    }
}
