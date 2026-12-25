#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Select-SnOpenedByExcludedRawData' {
    It 'drops Guest Guest tickets and their child rows' {
        $result = Select-SnOpenedByExcludedRawData `
            -Incidents @(
                [pscustomobject]@{ sys_id = 'inc1'; 'opened_by.name' = 'Agent One'; opened_by = 'a1' }
                [pscustomobject]@{ sys_id = 'incg'; 'opened_by.name' = 'Guest Guest'; opened_by = 'Guest Guest' }
            ) `
            -ReqItems @(
                [pscustomobject]@{ sys_id = 'ritm1'; opened_by = 'Agent Two' }
                [pscustomobject]@{ sys_id = 'ritmg'; opened_by = 'Guest Guest' }
            ) `
            -Tasks @(
                [pscustomobject]@{ sys_id = 't1'; request_item = 'ritm1' }
                [pscustomobject]@{ sys_id = 'tg'; request_item = 'ritmg' }
            ) `
            -Journals @(
                [pscustomobject]@{ sys_id = 'j1'; element_id = 'inc1' }
                [pscustomobject]@{ sys_id = 'jg'; element_id = 'incg' }
            ) `
            -StateChanges @(
                [pscustomobject]@{ sys_id = 's1'; documentkey = 'inc1' }
                [pscustomobject]@{ sys_id = 'sg'; documentkey = 'ritmg' }
            ) `
            -OpenedByExcludeName 'Guest Guest'

        $result.DroppedIncidentCount | Should -Be 1
        $result.DroppedReqItemCount | Should -Be 1
        $result.Incidents.sys_id | Should -Be @('inc1')
        $result.ReqItems.sys_id | Should -Be @('ritm1')
        $result.Tasks.sys_id | Should -Be @('t1')
        $result.Journals.sys_id | Should -Be @('j1')
        $result.StateChanges.sys_id | Should -Be @('s1')
    }

    It 'keeps Guest Guest tickets whose short description contains BSP New Hire Equipment Request' {
        $result = Select-SnOpenedByExcludedRawData `
            -Incidents @(
                [pscustomobject]@{
                    sys_id            = 'incbsp'
                    'opened_by.name'  = 'Guest Guest'
                    short_description = 'BSP New Hire Equipment Request for Austin'
                }
            ) `
            -ReqItems @() `
            -Tasks @() `
            -Journals @(
                [pscustomobject]@{ sys_id = 'jbsp'; element_id = 'incbsp' }
            ) `
            -StateChanges @() `
            -OpenedByExcludeName 'Guest Guest'

        $result.DroppedIncidentCount | Should -Be 0
        $result.Incidents.sys_id | Should -Be @('incbsp')
        $result.Journals.sys_id | Should -Be @('jbsp')
    }
}
