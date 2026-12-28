#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $modulePath = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
    Import-Module $modulePath -Force

    $script:TestCredential = [pscredential]::new(
        'test.user',
        (ConvertTo-SecureString 'not-a-real-password' -AsPlainText -Force)
    )

    $script:TestSettings = [pscustomobject]@{
        InstanceUrl                 = 'https://example.service-now.com'
        ServiceOfferingName         = 'AAES North American IT Workspace'
        CompanyExcludePrefix        = 'BSI'
        HistoryMonths               = 12
        PageSize                    = 1000
        IncrementalOverlapMinutes   = 1440
        MaxRetries                  = 5
        RequestTimeoutSec           = 30
        CredentialTarget            = 'ServiceNow-HelpDeskMetrics-Test'
        DataRoot                    = './data'
    }

    function New-ExtractTempRoot {
        $root = Join-Path ([System.IO.Path]::GetTempPath()) ("SnExtract-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $root 'raw') | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'state') | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'curated') | Out-Null
        $root
    }
}

Describe 'Invoke-SnExtract watermark behavior' {
    BeforeEach {
        Mock Write-SnLog { } -ModuleName SnMetrics
        $script:TempRoot = New-ExtractTempRoot
    }

    AfterEach {
        if ($script:TempRoot -and (Test-Path -LiteralPath $script:TempRoot)) {
            Remove-Item -LiteralPath $script:TempRoot -Recurse -Force
        }
    }

    It 'does not advance watermarks when a raw CSV write fails' {
        $wmPath = Join-Path $script:TempRoot 'state' 'watermarks.json'
        $original = @{
            incident     = '2026-11-01 00:00:00'
            sc_req_item  = '2026-11-01 00:00:00'
            UpdatedAtUtc = '2026-11-01T00:00:00.0000000Z'
        } | ConvertTo-Json
        Set-Content -LiteralPath $wmPath -Value $original -Encoding utf8

        $access = @(
            [pscustomobject]@{ Table = 'sys_audit'; Readable = $true; StatusCode = 200 }
            [pscustomobject]@{ Table = 'metric_instance'; Readable = $false; StatusCode = 403 }
        ) | ConvertTo-Json
        Set-Content -LiteralPath (Join-Path $script:TempRoot 'state' 'access.json') -Value $access -Encoding utf8

        Mock Get-SnTableRecords -ModuleName SnMetrics -MockWith {
            param($Table)
            switch ($Table) {
                'core_company' {
                    return @([pscustomobject]@{ sys_id = 'co1'; name = 'BSI Test' })
                }
                'incident' {
                    return @(
                        [pscustomobject]@{
                            sys_id         = 'inc1'
                            number         = 'INC001'
                            opened_at      = '2026-12-01 00:00:00'
                            active         = 'true'
                            sys_updated_on = '2026-12-16 08:00:00'
                        }
                    )
                }
                'sc_req_item' {
                    return @()
                }
                default { return @() }
            }
        }

        Mock Get-SnRecordsByIdBatch -ModuleName SnMetrics -MockWith { return @() }

        Mock Export-SnCsv -ModuleName SnMetrics -MockWith {
            param($InputObject, $Path)
            if ($Path -match 'incident\.csv$') {
                throw 'simulated disk failure writing incident.csv'
            }
            # Allow excluded_companies.csv and other writes before the failure point.
            $dir = Split-Path -Parent $Path
            if (-not (Test-Path -LiteralPath $dir)) {
                New-Item -ItemType Directory -Path $dir -Force | Out-Null
            }
            'ok' | Set-Content -LiteralPath $Path -Encoding utf8
        }

        Mock Save-SnWatermarks -ModuleName SnMetrics -MockWith {
            throw 'Save-SnWatermarks should not be called after a write failure'
        }

        { Invoke-SnExtract -Mode Incremental -Settings $script:TestSettings `
                -Credential $script:TestCredential -DataRoot $script:TempRoot } |
            Should -Throw -ExpectedMessage '*incident.csv*'

        Should -Invoke Save-SnWatermarks -ModuleName SnMetrics -Times 0

        $disk = Get-Content -LiteralPath $wmPath -Raw | ConvertFrom-Json
        $disk.incident | Should -Be '2026-11-01 00:00:00'
        $disk.sc_req_item | Should -Be '2026-11-01 00:00:00'

        $runLog = Import-Csv -LiteralPath (Join-Path $script:TempRoot 'curated' 'RunLog.csv') -Encoding utf8
        $runLog[-1].Status | Should -Be 'Failed'
    }

    It 'writes watermarks and Success RunLog after a successful Full extract' {
        Mock Get-SnTableRecords -ModuleName SnMetrics -MockWith {
            param($Table)
            switch ($Table) {
                'core_company' { return @() }
                'incident' {
                    return @(
                        [pscustomobject]@{
                            sys_id         = 'inc1'
                            number         = 'INC001'
                            opened_at      = '2026-12-01 00:00:00'
                            active         = 'true'
                            sys_updated_on = '2026-12-16 09:00:00'
                        }
                    )
                }
                'sc_req_item' {
                    return @(
                        [pscustomobject]@{
                            sys_id         = 'ritm1'
                            number         = 'RITM001'
                            opened_at      = '2026-12-01 00:00:00'
                            active         = 'true'
                            sys_updated_on = '2026-12-16 10:00:00'
                        }
                    )
                }
                default { return @() }
            }
        }

        Mock Get-SnRecordsByIdBatch -ModuleName SnMetrics -MockWith { return @() }

        # No access.json → state changes skipped with warning (mocked Write-SnLog).
        $result = Invoke-SnExtract -Mode Full -Settings $script:TestSettings `
            -Credential $script:TestCredential -DataRoot $script:TempRoot

        $result.Status | Should -Be 'Success'
        $result.Mode | Should -Be 'Full'

        $wmPath = Join-Path $script:TempRoot 'state' 'watermarks.json'
        Test-Path -LiteralPath $wmPath | Should -BeTrue
        $wm = Get-Content -LiteralPath $wmPath -Raw | ConvertFrom-Json
        $wm.incident | Should -Be '2026-12-16 09:00:00'
        $wm.sc_req_item | Should -Be '2026-12-16 10:00:00'

        $runLog = Import-Csv -LiteralPath (Join-Path $script:TempRoot 'curated' 'RunLog.csv') -Encoding utf8
        $runLog[-1].Status | Should -Be 'Success'
        $runLog[-1].Mode | Should -Be 'Full'

        Test-Path -LiteralPath (Join-Path $script:TempRoot 'state' 'excluded_companies.csv') | Should -BeTrue
        @(Import-SnCsv -Path (Join-Path $script:TempRoot 'raw' 'incident.csv')).Count | Should -Be 1
    }

    It 'fetches related rows on Browser list.do extract using the Chrome cookie session' {
        $browserSettings = $script:TestSettings.PSObject.Copy()
        $browserSettings | Add-Member -NotePropertyName AuthMode -NotePropertyValue 'Browser' -Force
        $browserSettings | Add-Member -NotePropertyName OpenedByExcludeName -NotePropertyValue 'Guest Guest' -Force
        $browserSettings | Add-Member -NotePropertyName BrowserLoginTimeoutSec -NotePropertyValue 5 -Force

        Mock Request-SnChromeLogin {
            [pscustomobject]@{
                ProfileDirectory = (Join-Path $script:TempRoot 'chrome-profile')
                DebugPort        = 9333
            }
        } -ModuleName SnMetrics
        Mock Get-SnChromeCookieSession {
            [pscustomobject]@{
                InstanceUrl  = 'https://example.service-now.com'
                CookieHeader = 'JSESSIONID=test'
                OwnsChrome   = $false
            }
        } -ModuleName SnMetrics
        Mock Test-SnAccess {
            $access = @(
                [pscustomobject]@{ Table = 'sys_audit'; Readable = $true; StatusCode = 200 }
            ) | ConvertTo-Json
            Set-Content -LiteralPath (Join-Path $script:TempRoot 'state' 'access.json') -Value $access -Encoding utf8
            return @()
        } -ModuleName SnMetrics
        Mock Get-SnExcludedCompanies {
            [pscustomobject]@{ Companies = @(); Clause = '' }
        } -ModuleName SnMetrics
        Mock Invoke-SnListDoCsvExport {
            param($Table)
            switch ($Table) {
                'incident' {
                    return @(
                        [pscustomobject]@{
                            sys_id         = 'inc1'
                            number         = 'INC001'
                            opened_at      = '2026-12-01 00:00:00'
                            active         = 'true'
                            sys_updated_on = '2026-12-16 09:00:00'
                        }
                    )
                }
                'sc_req_item' {
                    return @(
                        [pscustomobject]@{
                            sys_id         = 'ritm1'
                            number         = 'RITM001'
                            opened_at      = '2026-12-01 00:00:00'
                            active         = 'true'
                            sys_updated_on = '2026-12-16 10:00:00'
                        }
                    )
                }
                default { return @() }
            }
        } -ModuleName SnMetrics
        Mock Get-SnRecordsByIdBatch {
            param($Table)
            if ($Table -eq 'sc_task') {
                return @([pscustomobject]@{ sys_id = 'task1'; request_item = 'ritm1'; sys_updated_on = '2026-12-16 10:00:00' })
            }
            if ($Table -eq 'sys_journal_field') {
                return @([pscustomobject]@{ sys_id = 'j1'; element_id = 'inc1'; sys_created_on = '2026-12-01 00:10:00' })
            }
            if ($Table -eq 'sys_audit') {
                return @([pscustomobject]@{ sys_id = 'a1'; documentkey = 'inc1'; sys_created_on = '2026-12-01 00:05:00' })
            }
            return @()
        } -ModuleName SnMetrics

        $result = Invoke-SnExtract -Mode Full -Settings $browserSettings -DataRoot $script:TempRoot `
            -SkipChromeLoginPrompt

        $result.Status | Should -Be 'Success'
        $result.Transport | Should -Be 'ListDo'
        Should -Invoke Get-SnChromeCookieSession -ModuleName SnMetrics -Times 1
        Should -Invoke Test-SnAccess -ModuleName SnMetrics -Times 1
        Should -Invoke Get-SnRecordsByIdBatch -ModuleName SnMetrics -Times 3
        @(Import-SnCsv -Path (Join-Path $script:TempRoot 'raw' 'sc_task.csv')).Count | Should -Be 1
        @(Import-SnCsv -Path (Join-Path $script:TempRoot 'raw' 'journal_comments.csv')).Count | Should -Be 1
        @(Import-SnCsv -Path (Join-Path $script:TempRoot 'raw' 'state_changes.csv')).Count | Should -Be 1
    }

    It 'keeps Browser ticket extract when the Chrome cookie session cannot be captured' {
        $browserSettings = $script:TestSettings.PSObject.Copy()
        $browserSettings | Add-Member -NotePropertyName AuthMode -NotePropertyValue 'Browser' -Force
        $browserSettings | Add-Member -NotePropertyName OpenedByExcludeName -NotePropertyValue 'Guest Guest' -Force

        Mock Request-SnChromeLogin {
            [pscustomobject]@{
                ProfileDirectory = (Join-Path $script:TempRoot 'chrome-profile')
                DebugPort        = 9333
            }
        } -ModuleName SnMetrics
        Mock Get-SnChromeCookieSession {
            throw 'Chrome remote debugging was not reachable on port 9333.'
        } -ModuleName SnMetrics
        Mock Get-SnExcludedCompanies {
            [pscustomobject]@{ Companies = @(); Clause = '' }
        } -ModuleName SnMetrics
        Mock Invoke-SnListDoCsvExport {
            param($Table)
            if ($Table -eq 'incident') {
                return @(
                    [pscustomobject]@{
                        sys_id         = 'inc1'
                        number         = 'INC001'
                        opened_at      = '2026-12-01 00:00:00'
                        active         = 'true'
                        sys_updated_on = '2026-12-16 09:00:00'
                    }
                )
            }
            return @()
        } -ModuleName SnMetrics
        Mock Test-SnAccess { throw 'Test-SnAccess should not run without a cookie session' } -ModuleName SnMetrics
        Mock Get-SnRecordsByIdBatch { throw 'Get-SnRecordsByIdBatch should not run without a cookie session' } -ModuleName SnMetrics

        $result = Invoke-SnExtract -Mode Full -Settings $browserSettings -DataRoot $script:TempRoot `
            -SkipChromeLoginPrompt

        $result.Status | Should -Be 'Success'
        $result.Transport | Should -Be 'ListDo'
        Should -Invoke Test-SnAccess -ModuleName SnMetrics -Times 0
        Should -Invoke Get-SnRecordsByIdBatch -ModuleName SnMetrics -Times 0
        @(Import-SnCsv -Path (Join-Path $script:TempRoot 'raw' 'incident.csv')).Count | Should -Be 1
        @(Import-SnCsv -Path (Join-Path $script:TempRoot 'raw' 'sc_task.csv')).Count | Should -Be 0
    }

    It 'keeps empty-company Guest Guest BSP tickets on Browser list.do extract and drops excluded companies' {
        $browserSettings = $script:TestSettings.PSObject.Copy()
        $browserSettings | Add-Member -NotePropertyName AuthMode -NotePropertyValue 'Browser' -Force
        $browserSettings | Add-Member -NotePropertyName OpenedByExcludeName -NotePropertyValue 'Guest Guest' -Force
        $browserSettings | Add-Member -NotePropertyName OpenedByExcludeKeepShortDescription -NotePropertyValue 'BSP New Hire Equipment Request' -Force
        $browserSettings | Add-Member -NotePropertyName CompanyExcludeContains -NotePropertyValue @('M.C.F. Equipment') -Force

        Mock Request-SnChromeLogin {
            [pscustomobject]@{
                ProfileDirectory = (Join-Path $script:TempRoot 'chrome-profile')
                DebugPort        = 9333
            }
        } -ModuleName SnMetrics
        Mock Get-SnChromeCookieSession {
            throw 'Chrome remote debugging was not reachable on port 9333.'
        } -ModuleName SnMetrics
        Mock Get-SnExcludedCompanies {
            [pscustomobject]@{
                Companies = @()
                Clause    = '^company.nameNOT LIKEBSI%^company.nameNOT LIKE%M.C.F. Equipment%^ORcompanyISEMPTY'
            }
        } -ModuleName SnMetrics
        Mock Invoke-SnListDoCsvExport {
            param($Table, $Query)
            $Query | Should -Not -Match 'company\.nameNOT LIKE'
            if ($Table -eq 'incident') {
                return @(
                    [pscustomobject]@{
                        sys_id            = 'incbsp'
                        number            = 'INCBSP'
                        opened_at         = '2026-12-01 00:00:00'
                        active            = 'true'
                        sys_updated_on    = '2026-12-16 09:00:00'
                        'company.name'    = ''
                        'opened_by.name'  = 'Guest Guest'
                        short_description = 'BSP New Hire Equipment Request'
                    }
                    [pscustomobject]@{
                        sys_id            = 'incbsi'
                        number            = 'INCBSI'
                        opened_at         = '2026-12-01 00:00:00'
                        active            = 'true'
                        sys_updated_on    = '2026-12-16 09:30:00'
                        'company.name'    = 'BSI Holdings'
                        'opened_by.name'  = 'Agent One'
                        short_description = 'VPN'
                    }
                    [pscustomobject]@{
                        sys_id            = 'incguest'
                        number            = 'INCGUEST'
                        opened_at         = '2026-12-01 00:00:00'
                        active            = 'true'
                        sys_updated_on    = '2026-12-16 09:45:00'
                        'company.name'    = ''
                        'opened_by.name'  = 'Guest Guest'
                        short_description = 'Laptop'
                    }
                )
            }
            return @()
        } -ModuleName SnMetrics

        $result = Invoke-SnExtract -Mode Full -Settings $browserSettings -DataRoot $script:TempRoot `
            -SkipChromeLoginPrompt

        $result.Status | Should -Be 'Success'
        $kept = @(Import-SnCsv -Path (Join-Path $script:TempRoot 'raw' 'incident.csv'))
        $kept.sys_id | Should -Be @('incbsp')
        $kept[0].'company.name' | Should -BeNullOrEmpty
    }

    It 'updates a stored open incident that a Full download no longer returns' {
        $incidentPath = Join-Path $script:TempRoot 'raw' 'incident.csv'
        @(
            [pscustomobject]@{
                sys_id                  = 'inc-missing'
                number                  = 'INC3384276'
                state                   = 'Work in progress'
                active                  = 'true'
                opened_at               = '2026-10-30 14:43:23'
                sys_updated_on          = '2026-12-10 12:33:39'
                'service_offering.name' = 'AAES North American IT Workspace'
                'company.name'          = 'SKIDATA US'
                'opened_by.name'        = 'Brenda Shively'
                short_description       = 'Microsoft Bookings is returning all invites'
                resolved_at             = ''
                closed_at               = ''
            }
        ) | Export-Csv -LiteralPath $incidentPath -Encoding utf8

        $wmPath = Join-Path $script:TempRoot 'state' 'watermarks.json'
        @{
            incident     = '2026-12-16 08:00:00'
            sc_req_item  = '2026-12-16 08:00:00'
            UpdatedAtUtc = '2026-12-16T08:00:00.0000000Z'
        } | ConvertTo-Json | Set-Content -LiteralPath $wmPath -Encoding utf8

        Mock Get-SnTableRecords -ModuleName SnMetrics -MockWith {
            param($Table)
            switch ($Table) {
                'core_company' { return @() }
                'incident' {
                    return @(
                        [pscustomobject]@{
                            sys_id         = 'inc1'
                            number         = 'INC001'
                            opened_at      = '2026-12-01 00:00:00'
                            state          = 'Open'
                            active         = 'true'
                            sys_updated_on = '2026-12-16 09:00:00'
                        }
                    )
                }
                default { return @() }
            }
        }
        Mock Get-SnAggregateCount { 1 } -ModuleName SnMetrics
        Mock Get-SnRecordsByIdBatch -ModuleName SnMetrics -MockWith {
            param($Table, $IdField)
            if ($Table -eq 'incident' -and $IdField -eq 'sys_id') {
                return @(
                    [pscustomobject]@{
                        sys_id                  = 'inc-missing'
                        number                  = 'INC3384276'
                        state                   = '7'
                        active                  = 'false'
                        opened_at               = '2026-10-30 14:43:23'
                        resolved_at             = '2026-12-21 15:00:00'
                        closed_at               = '2026-12-21 16:00:00'
                        sys_updated_on          = '2026-12-21 16:00:00'
                        'service_offering.name' = 'AAES North American IT Workspace'
                        'company.name'          = 'SKIDATA US'
                        'opened_by.name'        = 'Brenda Shively'
                        short_description       = 'Microsoft Bookings is returning all invites'
                    }
                )
            }
            return @()
        }

        $result = Invoke-SnExtract -Mode Full -Settings $script:TestSettings `
            -Credential $script:TestCredential -DataRoot $script:TempRoot

        $result.Status | Should -Be 'Success'
        $rows = @(Import-SnCsv -Path $incidentPath)
        $closed = @($rows | Where-Object { $_.number -eq 'INC3384276' })
        $closed.Count | Should -Be 1
        $closed[0].state | Should -Be 'Closed'
        $closed[0].resolved_at | Should -Be '2026-12-21 15:00:00'

        $wm = Get-Content -LiteralPath $wmPath -Raw | ConvertFrom-Json
        $wm.incident | Should -Be '2026-12-21 16:00:00'
    }

    It 'does not look up missing open tickets during an Incremental extract' {
        $incidentPath = Join-Path $script:TempRoot 'raw' 'incident.csv'
        @(
            [pscustomobject]@{
                sys_id         = 'inc-missing'
                number         = 'INC3384276'
                state          = 'Work in progress'
                active         = 'true'
                opened_at      = '2026-10-30 14:43:23'
                sys_updated_on = '2026-12-10 12:33:39'
            }
        ) | Export-Csv -LiteralPath $incidentPath -Encoding utf8

        $wmPath = Join-Path $script:TempRoot 'state' 'watermarks.json'
        @{
            incident     = '2026-12-16 08:00:00'
            sc_req_item  = '2026-12-16 08:00:00'
            UpdatedAtUtc = '2026-12-16T08:00:00.0000000Z'
        } | ConvertTo-Json | Set-Content -LiteralPath $wmPath -Encoding utf8

        Mock Get-SnTableRecords -ModuleName SnMetrics -MockWith {
            param($Table)
            switch ($Table) {
                'core_company' { return @() }
                default { return @() }
            }
        }
        Mock Get-SnAggregateCount { throw 'aggregate count should not run for Incremental' } -ModuleName SnMetrics
        Mock Get-SnRecordsByIdBatch { return @() } -ModuleName SnMetrics

        $result = Invoke-SnExtract -Mode Incremental -Settings $script:TestSettings `
            -Credential $script:TestCredential -DataRoot $script:TempRoot

        $result.Status | Should -Be 'Success'
        $rows = @(Import-SnCsv -Path $incidentPath)
        $rows.Count | Should -Be 1
        $rows[0].state | Should -Be 'Work in progress'
        Should -Invoke Get-SnAggregateCount -ModuleName SnMetrics -Times 0
    }
}
