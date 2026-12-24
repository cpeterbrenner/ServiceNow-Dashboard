#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'New-SnReconciliationQuery' {
    BeforeAll {
        $script:Offering = 'AAES North American IT Workspace'
        $script:Bsi = '^companyNOT INabc^ORcompanyISEMPTY'
    }

    It 'builds an opened query with month bounds and BSI clause' {
        $q = New-SnReconciliationQuery -Table incident -Metric Opened `
            -ServiceOfferingName $script:Offering `
            -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01' `
            -BsiClause $script:Bsi

        $q | Should -Match 'service_offering\.name=AAES North American IT Workspace'
        $q | Should -Match "opened_at>=javascript:gs\.dateGenerate\('2026-06-01','00:00:00'\)"
        $q | Should -Match "opened_at<javascript:gs\.dateGenerate\('2026-07-01','00:00:00'\)"
        $q | Should -Match 'companyNOT INabc'
        $q | Should -Match 'companyISEMPTY'
    }

    It 'builds an incident resolved query with stateIN6,7 and resolved_at' {
        $q = New-SnReconciliationQuery -Table incident -Metric Resolved `
            -ServiceOfferingName $script:Offering `
            -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01'

        $q | Should -Match 'stateIN6,7'
        $q | Should -Match 'resolved_at>='
        $q | Should -Match 'resolved_at<'
        $q | Should -Not -Match 'opened_at>='
    }

    It 'adds HistoryMonths opened_at floor on Resolved when OpenedSinceDate is set' {
        $q = New-SnReconciliationQuery -Table incident -Metric Resolved `
            -ServiceOfferingName $script:Offering `
            -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01' `
            -MonthStartTime '04:00:00' -MonthEndExclusiveTime '04:00:00' `
            -OpenedSinceDate '2025-12-17'

        $q | Should -Match "resolved_at>=javascript:gs\.dateGenerate\('2026-06-01','04:00:00'\)"
        $q | Should -Match "opened_at>=javascript:gs\.dateGenerate\('2025-12-17','00:00:00'\)"
    }

    It 'accepts non-midnight UTC bound times for Eastern month windows' {
        $q = New-SnReconciliationQuery -Table incident -Metric Opened `
            -ServiceOfferingName $script:Offering `
            -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01' `
            -MonthStartTime '04:00:00' -MonthEndExclusiveTime '04:00:00'

        $q | Should -Match "opened_at>=javascript:gs\.dateGenerate\('2026-06-01','04:00:00'\)"
        $q | Should -Match "opened_at<javascript:gs\.dateGenerate\('2026-07-01','04:00:00'\)"
    }

    It 'builds a request resolved query with state=3 and closed_at' {
        $q = New-SnReconciliationQuery -Table sc_req_item -Metric Resolved `
            -ServiceOfferingName $script:Offering `
            -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01'

        $q | Should -Match 'state=3'
        $q | Should -Match 'closed_at>='
        $q | Should -Match 'closed_at<'
    }

    It 'uses numeric state codes for Display style (list.do encoded queries)' {
        $inc = New-SnReconciliationQuery -Table incident -Metric Resolved `
            -ServiceOfferingName $script:Offering `
            -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01' `
            -StateStyle Display
        $inc | Should -Match 'stateIN6,7'
        $inc | Should -Not -Match 'stateINClosed'

        $req = New-SnReconciliationQuery -Table sc_req_item -Metric Resolved `
            -ServiceOfferingName $script:Offering `
            -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01' `
            -StateStyle Display
        $req | Should -Match 'state=3'
        $req | Should -Not -Match 'Closed Complete'
    }

    It 'adds the Guest Guest exclusion and the BSP New Hire exception' {
        $base = New-SnReconciliationQuery -Table incident -Metric Opened `
            -ServiceOfferingName $script:Offering `
            -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01'
        $q = Add-SnOpenedByExclusionQuery -Query $base -OpenedByExcludeName 'Guest Guest' `
            -KeepShortDescription 'BSP New Hire Equipment Request'

        $q | Should -Match '\^opened_by\.name!=Guest Guest\^NQ'
        $q | Should -Match 'short_descriptionLIKE%BSP New Hire Equipment Request%$'
    }

    It 'omits BSI clause when empty' {
        $q = New-SnReconciliationQuery -Table incident -Metric Opened `
            -ServiceOfferingName $script:Offering `
            -MonthStartDate '2026-06-01' -MonthEndExclusiveDate '2026-07-01' `
            -BsiClause ''

        $q | Should -Not -Match 'companyNOT IN'
    }
}
