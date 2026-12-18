#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Get-RequestResolver' {
    It 'uses closed_by when on the roster' {
        $key = Get-RequestResolver -ClosedByKey 'roster1' -RequestItemSysId 'ritm1' `
            -Tasks @() -RosterSysIds @('roster1', 'roster2')
        $key | Should -Be 'roster1'
    }

    It 'falls back to last closed sc_task closed_by' {
        $tasks = @(
            [pscustomobject]@{
                request_item = 'ritm1'
                state        = '3'
                closed_at    = '2026-06-01 10:00:00'
                closed_by    = 'taskagent1'
            }
            [pscustomobject]@{
                request_item = 'ritm1'
                state        = '3'
                closed_at    = '2026-06-02 10:00:00'
                closed_by    = 'taskagent2'
            }
            [pscustomobject]@{
                request_item = 'other'
                state        = '3'
                closed_at    = '2026-06-03 10:00:00'
                closed_by    = 'ignore'
            }
        )

        $key = Get-RequestResolver -ClosedByKey 'not-on-roster' -RequestItemSysId 'ritm1' `
            -Tasks $tasks -RosterSysIds @('roster1')
        $key | Should -Be 'taskagent2'
    }

    It 'returns closed_by when no closed tasks exist' {
        $key = Get-RequestResolver -ClosedByKey 'anyone' -RequestItemSysId 'ritm1' `
            -Tasks @() -RosterSysIds @('roster1')
        $key | Should -Be 'anyone'
    }

    It 'maps list.do display-name closed_by to roster sys_id' {
        $map = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
        $map['Billy Staton'] = 'roster1'
        $key = Get-RequestResolver -ClosedByKey 'Billy Staton' -RequestItemSysId 'ritm1' `
            -Tasks @() -RosterSysIds @('roster1') -PersonToSysId $map
        $key | Should -Be 'roster1'
    }
}
