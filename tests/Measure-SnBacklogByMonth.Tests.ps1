#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
    $script:MeasuresPath = Join-Path $repoRoot 'powerbi' 'ServiceDesk' 'ServiceDesk.SemanticModel' 'definition' 'tables' '_Measures.tmdl'
    $script:MeasuresText = Get-Content -LiteralPath $script:MeasuresPath -Raw -Encoding utf8
}

Describe 'Measure-SnBacklogByMonth' {
    It 'counts tickets still open and tickets resolved after the as-of date' {
        $tickets = @(
            [pscustomobject]@{ OpenedDate = '2026-10-02'; State = 'In Progress'; IsResolved = 0; EndDate = $null }
            [pscustomobject]@{ OpenedDate = '2026-10-10'; State = 'Resolved'; IsResolved = 1; EndDate = '2026-11-04' }
            [pscustomobject]@{ OpenedDate = '2026-10-12'; State = 'Closed'; IsResolved = 1; EndDate = '2026-10-20' }
            [pscustomobject]@{ OpenedDate = '2026-11-02'; State = 'New'; IsResolved = 0; EndDate = $null }
            [pscustomobject]@{ OpenedDate = '2026-09-15'; State = 'Cancelled'; IsResolved = 0; EndDate = $null }
        )

        Measure-SnBacklogByMonth -Ticket $tickets -AsOf ([datetime]'2026-10-31') | Should -Be 2
        Measure-SnBacklogByMonth -Ticket $tickets -AsOf ([datetime]'2026-11-30') | Should -Be 2
    }

    It 'returns zero when no ticket was open on the as-of date' {
        $tickets = @(
            [pscustomobject]@{ OpenedDate = '2026-10-12'; State = 'Closed Complete'; IsResolved = 1; EndDate = '2026-10-18' }
        )

        Measure-SnBacklogByMonth -Ticket $tickets -AsOf ([datetime]'2026-10-31') | Should -Be 0
    }

    It 'keeps the Backlog by Month measure aligned with the same as-of rule' {
        $pattern = "(?ms)^\tmeasure 'Backlog by Month' =.*?(?=^\tmeasure |\tcolumn Dummy|\z)"
        $block = [regex]::Match($script:MeasuresText, $pattern).Value
        $block | Should -Match 'Backlog As Of Date'
        $block | Should -Match 'REMOVEFILTERS \( DimDate \)'
        $block | Should -Match 'FactTicket\[OpenedDate\] <= AsOf'
        $block | Should -Match 'FactTicket\[EndDate\] > AsOf'
        $block | Should -Match 'Cancelled'
    }
}
