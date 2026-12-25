#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $modulePath = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
    Import-Module $modulePath -Force
}

Describe 'New-SnBsiExclusionClause' {
    It 'returns empty string when no company ids' {
        New-SnBsiExclusionClause -CompanySysIds @() | Should -Be ''
        New-SnBsiExclusionClause | Should -Be ''
    }

    It 'builds NOT IN plus ISEMPTY clause' {
        $clause = New-SnBsiExclusionClause -CompanySysIds @('aaa', 'bbb')
        $clause | Should -Be '^companyNOT INaaa,bbb^ORcompanyISEMPTY'
    }

    It 'builds compact name-prefix LIKE clause for list.do' {
        $clause = New-SnBsiExclusionClause -CompanyExcludePrefix 'BSI'
        $clause | Should -Be '^company.nameNOT LIKEBSI%^ORcompanyISEMPTY'
    }

    It 'adds a contains LIKE clause for M.C.F. Equipment' {
        $clause = New-SnBsiExclusionClause -CompanyExcludePrefix 'BSI' -CompanyExcludeContains @('M.C.F. Equipment')
        $clause | Should -Be '^company.nameNOT LIKEBSI%^company.nameNOT LIKE%M.C.F. Equipment%^ORcompanyISEMPTY'
    }

    It 'adds a contains LIKE clause for Dock & Door Holding' {
        $clause = New-SnBsiExclusionClause -CompanyExcludePrefix 'BSI' -CompanyExcludeContains @('Dock & Door Holding')
        $clause | Should -Be '^company.nameNOT LIKEBSI%^company.nameNOT LIKE%Dock & Door Holding%^ORcompanyISEMPTY'
    }
}

Describe 'Resolve-SnExtractMode' {
    It 'Auto is Full when watermarks.json is missing' {
        $missing = Join-Path ([System.IO.Path]::GetTempPath()) ("wm-missing-" + [guid]::NewGuid().ToString('N') + '.json')
        Resolve-SnExtractMode -Mode Auto -WatermarksPath $missing | Should -Be 'Full'
    }

    It 'Auto is Incremental when watermarks.json exists' {
        $path = Join-Path ([System.IO.Path]::GetTempPath()) ("wm-present-" + [guid]::NewGuid().ToString('N') + '.json')
        try {
            Set-Content -LiteralPath $path -Value '{"incident":"2026-01-01 00:00:00"}' -Encoding utf8
            Resolve-SnExtractMode -Mode Auto -WatermarksPath $path | Should -Be 'Incremental'
        }
        finally {
            Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
        }
    }

    It 'passes through explicit Full and Incremental' {
        $missing = Join-Path ([System.IO.Path]::GetTempPath()) 'nope.json'
        Resolve-SnExtractMode -Mode Full -WatermarksPath $missing | Should -Be 'Full'
        Resolve-SnExtractMode -Mode Incremental -WatermarksPath $missing | Should -Be 'Incremental'
    }
}

Describe 'New-SnTicketQuery' {
    BeforeAll {
        $script:Offering = 'AAES North American IT Workspace'
        $script:AsOf = [datetime]::ParseExact(
            '2026-12-16 15:30:00',
            'yyyy-MM-dd HH:mm:ss',
            [System.Globalization.CultureInfo]::InvariantCulture,
            [System.Globalization.DateTimeStyles]::AssumeUniversal -bor
            [System.Globalization.DateTimeStyles]::AdjustToUniversal
        )
    }

    It 'builds Full query with opened_at OR active and no BSI clause' {
        $q = New-SnTicketQuery -Mode Full -ServiceOfferingName $script:Offering `
            -HistoryMonths 12 -AsOfUtc $script:AsOf

        $q | Should -Be "service_offering.name=$script:Offering^opened_at>=javascript:gs.dateGenerate('2025-12-16','00:00:00')^ORactive=true"
    }

    It 'appends BSI clause to Full query' {
        $clause = New-SnBsiExclusionClause -CompanySysIds @('c1', 'c2')
        $q = New-SnTicketQuery -Mode Full -ServiceOfferingName $script:Offering `
            -HistoryMonths 12 -BsiClause $clause -AsOfUtc $script:AsOf

        $q | Should -Match '\^ORactive=true\^companyNOT INc1,c2\^ORcompanyISEMPTY$'
    }

    It 'builds Incremental query from watermark minus overlap' {
        # watermark 2026-12-15 10:30:00 minus 1440 minutes = 2026-12-14 10:30:00
        $q = New-SnTicketQuery -Mode Incremental -ServiceOfferingName $script:Offering `
            -WatermarkUtc '2026-12-15 10:30:00' -OverlapMinutes 1440

        $q | Should -Be "service_offering.name=$script:Offering^sys_updated_on>=javascript:gs.dateGenerate('2026-12-14','10:30:00')"
    }

    It 'appends BSI clause to Incremental query' {
        $clause = '^companyNOT INx^ORcompanyISEMPTY'
        $q = New-SnTicketQuery -Mode Incremental -ServiceOfferingName $script:Offering `
            -WatermarkUtc '2026-12-15 00:00:00' -OverlapMinutes 0 -BsiClause $clause

        $q | Should -Be "service_offering.name=$script:Offering^sys_updated_on>=javascript:gs.dateGenerate('2026-12-15','00:00:00')^companyNOT INx^ORcompanyISEMPTY"
    }

    It 'adds the Guest Guest exclusion and the BSP New Hire exception' {
        $base = New-SnTicketQuery -Mode Full -ServiceOfferingName $script:Offering `
            -HistoryMonths 12 -AsOfUtc $script:AsOf
        $q = Add-SnOpenedByExclusionQuery -Query $base -OpenedByExcludeName 'Guest Guest' `
            -KeepShortDescription 'BSP New Hire Equipment Request'

        $q | Should -Match '\^opened_by\.name!=Guest Guest\^NQ'
        $q | Should -Match '\^opened_by\.name=Guest Guest\^short_descriptionLIKE%BSP New Hire Equipment Request%$'
    }

    It 'throws when Incremental has no watermark' {
        { New-SnTicketQuery -Mode Incremental -ServiceOfferingName $script:Offering } |
            Should -Throw -ExpectedMessage '*WatermarkUtc*'
    }
}

Describe 'Get-SnExtractFieldList' {
    It 'includes .name dot-walks and active on incident' {
        $fields = Get-SnExtractFieldList -Table incident
        $fields | Should -Match 'opened_by\.name'
        $fields | Should -Match 'caller_id\.name'
        $fields | Should -Match 'assigned_to\.name'
        $fields | Should -Match 'resolved_by\.name'
        $fields | Should -Match '(^|,)active(,|$)'
        $fields | Should -Match 'sys_updated_on'
        $fields | Should -Match 'short_description'
    }

    It 'includes closed_by.name and active on sc_req_item' {
        $fields = Get-SnExtractFieldList -Table sc_req_item
        $fields | Should -Match 'closed_by\.name'
        $fields | Should -Match 'opened_by\.name'
        $fields | Should -Match 'requested_for\.name'
        $fields | Should -Match '(^|,)active(,|$)'
        $fields | Should -Match 'short_description'
    }

    It 'includes sys_id on journal and audit for merge keys' {
        (Get-SnExtractFieldList -Table sys_journal_field) | Should -Match '^sys_id,'
        (Get-SnExtractFieldList -Table sys_audit) | Should -Match '^sys_id,'
    }
}
