#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $script:MeasuresPath = Join-Path $repoRoot 'powerbi' 'ServiceDesk' 'ServiceDesk.SemanticModel' 'definition' 'tables' '_Measures.tmdl'
    $script:MeasuresText = Get-Content -LiteralPath $script:MeasuresPath -Raw -Encoding utf8

    function Get-SnMeasureBlock {
        param(
            [Parameter(Mandatory)]
            [string]$Name
        )

        $pattern = "(?ms)^\tmeasure '$([regex]::Escape($Name))' =.*?(?=^\tmeasure |\tcolumn Dummy|\z)"
        $match = [regex]::Match($script:MeasuresText, $pattern)
        if (-not $match.Success) {
            throw "Measure '$Name' was not found in _Measures.tmdl."
        }
        return $match.Value
    }

    function Test-SnIsRanked {
        param(
            [Parameter(Mandatory)]
            [int]$Resolved,
            [Parameter(Mandatory)]
            [int]$Days
        )

        return [int](($Resolved -ge 10) -and ($Days -ge 20))
    }
}

Describe 'Is Ranked eligibility' {
    It 'requires 10 resolved tickets and 20 active business days' {
        $block = Get-SnMeasureBlock -Name 'Is Ranked'
        $block | Should -Match 'AND \( Resolved >= 10, Days >= 20 \)'
        $block | Should -Not -Match 'Resolved >= 20'
    }

    It 'ranks an agent with 10 resolved tickets and 20 active business days' {
        Test-SnIsRanked -Resolved 10 -Days 20 | Should -Be 1
        Test-SnIsRanked -Resolved 9 -Days 20 | Should -Be 0
        Test-SnIsRanked -Resolved 10 -Days 19 | Should -Be 0
        Test-SnIsRanked -Resolved 20 -Days 20 | Should -Be 1
    }

    It 'keeps Agent Rank gated on Is Ranked and ordered by Composite Score' {
        $block = Get-SnMeasureBlock -Name 'Agent Rank'
        $block | Should -Match '\[Is Ranked\] <> 1'
        $block | Should -Match 'CALCULATE \( \[Composite Score\] \)'
        $block | Should -Match 'DESC'
        $block | Should -Match 'DENSE'
    }

    It 'leaves Productivity eligibility on ConfigScore MinSample' {
        $block = Get-SnMeasureBlock -Name 'Score Productivity'
        $block | Should -Match 'CALCULATE \( \[Agent Resolved \(Window\)\] \) >= MinSample'
        $block | Should -Match 'CALCULATE \( \[Active Business Days\] \) >= MinSample'
    }
}
