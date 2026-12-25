#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
    $script:Settings = [pscustomobject]@{
        CompanyExcludePrefix   = 'BSI'
        CompanyExcludeContains = @('M.C.F. Equipment', 'SDA Sales US')
    }
}

Describe 'Select-SnCompanyExcludedRawData' {
    It 'drops excluded companies and their child rows, and keeps empty company' {
        $result = Select-SnCompanyExcludedRawData `
            -Incidents @(
                [pscustomobject]@{ sys_id = 'inc1'; 'company.name' = 'Acme' }
                [pscustomobject]@{ sys_id = 'incempty'; 'company.name' = '' }
                [pscustomobject]@{ sys_id = 'incbsi'; 'company.name' = 'BSI Holdings' }
                [pscustomobject]@{ sys_id = 'incmcf'; 'company.name' = 'North M.C.F. Equipment LLC' }
            ) `
            -ReqItems @(
                [pscustomobject]@{ sys_id = 'ritm1'; 'company.name' = 'PDS Sales US' }
                [pscustomobject]@{ sys_id = 'ritmsda'; 'company.name' = 'SDA Sales US East' }
            ) `
            -Tasks @(
                [pscustomobject]@{ sys_id = 't1'; request_item = 'ritm1' }
                [pscustomobject]@{ sys_id = 'tsda'; request_item = 'ritmsda' }
            ) `
            -Journals @(
                [pscustomobject]@{ sys_id = 'j1'; element_id = 'inc1' }
                [pscustomobject]@{ sys_id = 'jempty'; element_id = 'incempty' }
                [pscustomobject]@{ sys_id = 'jbsi'; element_id = 'incbsi' }
            ) `
            -StateChanges @(
                [pscustomobject]@{ sys_id = 's1'; documentkey = 'inc1' }
                [pscustomobject]@{ sys_id = 'smcf'; documentkey = 'incmcf' }
            ) `
            -Settings $script:Settings

        $result.DroppedIncidentCount | Should -Be 2
        $result.DroppedReqItemCount | Should -Be 1
        $result.Incidents.sys_id | Should -Be @('inc1', 'incempty')
        $result.ReqItems.sys_id | Should -Be @('ritm1')
        $result.Tasks.sys_id | Should -Be @('t1')
        $result.Journals.sys_id | Should -Be @('j1', 'jempty')
        $result.StateChanges.sys_id | Should -Be @('s1')
    }

    It 'keeps an empty-company Guest Guest BSP New Hire ticket' {
        $result = Select-SnCompanyExcludedRawData `
            -Incidents @(
                [pscustomobject]@{
                    sys_id            = 'incbsp'
                    'company.name'    = ''
                    'opened_by.name'  = 'Guest Guest'
                    short_description = 'BSP New Hire Equipment Request'
                }
            ) `
            -Settings $script:Settings

        $result.DroppedIncidentCount | Should -Be 0
        $result.Incidents.sys_id | Should -Be @('incbsp')
    }
}
