#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

Describe 'Invoke-DailyRun.ps1' {
    BeforeAll {
        $repoRoot = Split-Path -Parent $PSScriptRoot
        $script:DailyRunPath = Join-Path $repoRoot 'scripts' 'Invoke-DailyRun.ps1'
        $script:RegisterPath = Join-Path $repoRoot 'scripts' 'Register-DailyTask.ps1'
    }

    It 'is implemented (not a Phase 0 stub) and orchestrates Extract → Transform → Reconciliation' {
        $content = Get-Content -LiteralPath $script:DailyRunPath -Raw
        $content | Should -Not -Match 'Phase 0 stub'
        $content | Should -BeLike '*Invoke-SnExtract*'
        $content | Should -BeLike '*Invoke-SnTransform*'
        $content | Should -BeLike '*Invoke-SnReconciliation*'
        $content | Should -BeLike '*DailyRun summary*'
        $content | Should -BeLike '*CopyTo*'
        $content | Should -BeLike "*failedStep = 'Extract'*"
        $content | Should -BeLike "*failedStep = 'Transform'*"
        $content | Should -BeLike "*failedStep = 'Reconciliation'*"
    }

    It 'supports optional curated+config copy after success' {
        $content = Get-Content -LiteralPath $script:DailyRunPath -Raw
        $content | Should -BeLike '*Copy-SnDailyOutputs*'
        $content | Should -BeLike "*Join-Path `$Destination 'curated'*"
        $content | Should -BeLike "*Join-Path `$Destination 'config'*"
        $content | Should -BeLike '*copied curated+config*'
    }

    It 'Register-DailyTask targets ServiceDesk Metrics Daily at 06:00 Mon–Fri with 60-minute limit' {
        $content = Get-Content -LiteralPath $script:RegisterPath -Raw
        $content | Should -Not -Match 'Phase 0 stub'
        $content | Should -BeLike '*ServiceDesk Metrics Daily*'
        $content | Should -BeLike '*06:00*'
        $content | Should -BeLike '*Monday, Tuesday, Wednesday, Thursday, Friday*'
        $content | Should -BeLike '*Minutes 60*'
        $content | Should -BeLike '*Interactive*'
        $content | Should -BeLike '*Unregister*'
        $content | Should -BeLike '*Invoke-DailyRun.ps1*'
    }
}
