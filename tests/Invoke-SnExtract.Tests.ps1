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
}
