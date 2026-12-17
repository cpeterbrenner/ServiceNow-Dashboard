#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $modulePath = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
    Import-Module $modulePath -Force

    $script:AsOf = [datetime]::ParseExact(
        '2026-12-16 12:00:00',
        'yyyy-MM-dd HH:mm:ss',
        [System.Globalization.CultureInfo]::InvariantCulture,
        [System.Globalization.DateTimeStyles]::AssumeUniversal -bor
        [System.Globalization.DateTimeStyles]::AdjustToUniversal
    )
}

Describe 'Select-SnRetainedRawData' {
    It 'keeps recent inactive tickets and drops old inactive tickets' {
        $incidents = @(
            [pscustomobject]@{
                sys_id = 'keep-recent'; opened_at = '2026-06-01 00:00:00'; active = 'false'
            }
            [pscustomobject]@{
                sys_id = 'drop-old'; opened_at = '2025-01-01 00:00:00'; active = 'false'
            }
            [pscustomobject]@{
                sys_id = 'keep-old-active'; opened_at = '2025-01-01 00:00:00'; active = 'true'
            }
        )

        $result = Select-SnRetainedRawData -Incidents $incidents -HistoryMonths 12 -AsOfUtc $script:AsOf
        $ids = @($result.Incidents.sys_id | Sort-Object)
        $ids | Should -Be @('keep-old-active', 'keep-recent')
        $result.DroppedIncidentCount | Should -Be 1
    }

    It 'drops child rows for expired parents' {
        $incidents = @(
            [pscustomobject]@{ sys_id = 'inc-keep'; opened_at = '2026-06-01 00:00:00'; active = 'false' }
            [pscustomobject]@{ sys_id = 'inc-drop'; opened_at = '2025-01-01 00:00:00'; active = 'false' }
        )
        $ritms = @(
            [pscustomobject]@{ sys_id = 'ritm-drop'; opened_at = '2025-01-01 00:00:00'; active = 'false' }
        )
        $tasks = @(
            [pscustomobject]@{ sys_id = 'task1'; request_item = 'ritm-drop' }
        )
        $journals = @(
            [pscustomobject]@{ sys_id = 'j1'; element_id = 'inc-keep' }
            [pscustomobject]@{ sys_id = 'j2'; element_id = 'inc-drop' }
        )
        $state = @(
            [pscustomobject]@{ sys_id = 'a1'; documentkey = 'inc-keep' }
            [pscustomobject]@{ sys_id = 'a2'; documentkey = 'inc-drop' }
            [pscustomobject]@{ sys_id = 'm1'; id = 'ritm-drop' }
        )

        $result = Select-SnRetainedRawData `
            -Incidents $incidents `
            -ReqItems $ritms `
            -Tasks $tasks `
            -Journals $journals `
            -StateChanges $state `
            -HistoryMonths 12 `
            -AsOfUtc $script:AsOf

        @($result.Incidents).Count | Should -Be 1
        @($result.ReqItems).Count | Should -Be 0
        @($result.Tasks).Count | Should -Be 0
        @($result.Journals).sys_id | Should -Be 'j1'
        @($result.StateChanges).sys_id | Should -Be 'a1'
    }
}
