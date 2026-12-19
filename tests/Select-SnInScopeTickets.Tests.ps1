#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
    $script:Settings = [pscustomobject]@{
        CompanyExcludePrefix = 'BSI'
        ServiceOfferingName  = 'AAES North American IT Workspace'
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
}
