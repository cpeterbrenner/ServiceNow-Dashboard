#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $modulePath = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
    Import-Module $modulePath -Force
}

Describe 'Merge-SnRawRecords' {
    It 'adds new rows and keeps a single row per sys_id' {
        $existing = @(
            [pscustomobject]@{ sys_id = 'a'; number = 'INC1'; sys_updated_on = '2026-01-01 00:00:00' }
        )
        $incoming = @(
            [pscustomobject]@{ sys_id = 'b'; number = 'INC2'; sys_updated_on = '2026-01-02 00:00:00' }
        )

        $merged = Merge-SnRawRecords -Existing $existing -Incoming $incoming
        $merged.Count | Should -Be 2
        ($merged.sys_id | Sort-Object) | Should -Be @('a', 'b')
    }

    It 'lets the later sys_updated_on win on update' {
        $existing = @(
            [pscustomobject]@{ sys_id = 'a'; number = 'OLD'; sys_updated_on = '2026-01-01 00:00:00' }
        )
        $incoming = @(
            [pscustomobject]@{ sys_id = 'a'; number = 'NEW'; sys_updated_on = '2026-01-02 00:00:00' }
        )

        $merged = Merge-SnRawRecords -Existing $existing -Incoming $incoming
        $merged.Count | Should -Be 1
        $merged[0].number | Should -Be 'NEW'
    }

    It 'keeps existing when incoming timestamp is older' {
        $existing = @(
            [pscustomobject]@{ sys_id = 'a'; number = 'NEW'; sys_updated_on = '2026-01-02 00:00:00' }
        )
        $incoming = @(
            [pscustomobject]@{ sys_id = 'a'; number = 'OLD'; sys_updated_on = '2026-01-01 00:00:00' }
        )

        $merged = Merge-SnRawRecords -Existing $existing -Incoming $incoming
        $merged[0].number | Should -Be 'NEW'
    }

    It 'produces no duplicate sys_ids when both sides share keys' {
        $existing = @(
            [pscustomobject]@{ sys_id = 'a'; sys_updated_on = '2026-01-01 00:00:00' }
            [pscustomobject]@{ sys_id = 'b'; sys_updated_on = '2026-01-01 00:00:00' }
        )
        $incoming = @(
            [pscustomobject]@{ sys_id = 'a'; sys_updated_on = '2026-01-03 00:00:00' }
            [pscustomobject]@{ sys_id = 'b'; sys_updated_on = '2026-01-01 00:00:00' }
            [pscustomobject]@{ sys_id = 'c'; sys_updated_on = '2026-01-01 00:00:00' }
        )

        $merged = Merge-SnRawRecords -Existing $existing -Incoming $incoming
        $merged.Count | Should -Be 3
        ($merged.sys_id | Group-Object | Where-Object { $_.Count -gt 1 }).Count | Should -Be 0
    }

    It 'falls back to sys_created_on for journal-style rows' {
        $existing = @(
            [pscustomobject]@{ sys_id = 'j1'; element_id = 't1'; sys_created_on = '2026-01-01 00:00:00' }
        )
        $incoming = @(
            [pscustomobject]@{ sys_id = 'j1'; element_id = 't1'; sys_created_on = '2026-01-02 00:00:00'; note = 'newer' }
        )

        $merged = Merge-SnRawRecords -Existing $existing -Incoming $incoming
        $merged.Count | Should -Be 1
        $merged[0].note | Should -Be 'newer'
    }
}
