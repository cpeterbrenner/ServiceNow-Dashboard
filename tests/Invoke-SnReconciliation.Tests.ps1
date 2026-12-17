#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force

    $script:TestCredential = [pscredential]::new(
        'test.user',
        (ConvertTo-SecureString 'not-a-real-password' -AsPlainText -Force)
    )
    $script:TestSettings = [pscustomobject]@{
        InstanceUrl         = 'https://example.service-now.com'
        ServiceOfferingName = 'AAES North American IT Workspace'
        CompanyExcludePrefix = 'BSI'
        RequestTimeoutSec   = 30
        MaxRetries          = 2
        CredentialTarget    = 'ServiceNow-HelpDeskMetrics-Test'
        DataRoot            = './data'
    }

    function New-ReconTempRoot {
        $root = Join-Path ([System.IO.Path]::GetTempPath()) ("SnRecon-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path (Join-Path $root 'curated') | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $root 'state') | Out-Null
        $root
    }
}

Describe 'Invoke-SnReconciliation' {
    BeforeEach {
        Mock Write-SnLog { } -ModuleName SnMetrics
        $script:TempRoot = New-ReconTempRoot
    }

    AfterEach {
        if ($script:TempRoot -and (Test-Path -LiteralPath $script:TempRoot)) {
            Remove-Item -LiteralPath $script:TempRoot -Recurse -Force
        }
    }

    It 'writes Reconciliation.csv, PASSes matching counts, and reports HasFailures false' {
        $fact = @(
            [pscustomobject]@{
                TicketKey = 'i1'; TicketType = 'Incident'; Priority = '2'; IsResolved = '1'
                ResolveMin = '30'; CompanyName = 'Acme'; OpenedDate = '2026-06-15'
                EndDate = '2026-06-20'; ResolvedByKey = 'agent1'
            }
            [pscustomobject]@{
                TicketKey = 'r1'; TicketType = 'Request'; Priority = '3'; IsResolved = '1'
                ResolveMin = '40'; CompanyName = 'Acme'; OpenedDate = '2026-06-10'
                EndDate = '2026-06-18'; ResolvedByKey = 'agent1'
            }
        )
        Export-SnCsv -InputObject $fact -Path (Join-Path $script:TempRoot 'curated' 'FactTicket.csv')
        Export-SnCsv -InputObject @(
            [pscustomobject]@{ AgentKey = 'agent1'; AgentName = 'A One' }
        ) -Path (Join-Path $script:TempRoot 'curated' 'DimAgent.csv')

        Mock Get-SnExcludedCompanies -ModuleName SnMetrics -MockWith {
            [pscustomobject]@{ Companies = @(); Clause = ''; Path = 'x' }
        }

        # 6 months × 2 tables × 2 metrics = 24 Aggregate calls; return 1 for June Incident/Request opened+resolved, else 0.
        Mock Get-SnAggregateCount -ModuleName SnMetrics -MockWith {
            param($Table, $Query)
            if ($Query -match "2026-06-01" -and $Query -match "2026-07-01") {
                return 1
            }
            return 0
        }

        $asOf = [datetime]::SpecifyKind([datetime]'2026-12-16 12:00:00', 'Utc')
        $summary = Invoke-SnReconciliation -Settings $script:TestSettings `
            -Credential $script:TestCredential -DataRoot $script:TempRoot `
            -MonthCount 6 -AsOfUtc $asOf

        $summary.HasFailures | Should -BeFalse
        $summary.FailCount | Should -Be 0
        Test-Path -LiteralPath $summary.Path | Should -BeTrue

        $csv = @(Import-Csv -LiteralPath $summary.Path -Encoding utf8)
        $csv.Count | Should -BeGreaterThan 20
        @($csv | Where-Object { $_.Status -eq 'FAIL' }).Count | Should -Be 0

        $juneIncOpened = $csv | Where-Object {
            $_.CheckType -eq 'Opened' -and $_.Table -eq 'incident' -and $_.MonthKey -eq '2026-06'
        }
        $juneIncOpened.ApiCount | Should -Be '1'
        $juneIncOpened.FactCount | Should -Be '1'
        $juneIncOpened.Status | Should -Be 'PASS'
    }

    It 'sets HasFailures when Aggregate and Fact differ by more than 1%' {
        $fact = @(
            [pscustomobject]@{
                TicketKey = 'i1'; TicketType = 'Incident'; Priority = '1'; IsResolved = '0'
                ResolveMin = ''; CompanyName = 'Acme'; OpenedDate = '2026-06-01'
                EndDate = ''; ResolvedByKey = ''
            }
        )
        Export-SnCsv -InputObject $fact -Path (Join-Path $script:TempRoot 'curated' 'FactTicket.csv')
        Export-SnCsv -InputObject @() -Path (Join-Path $script:TempRoot 'curated' 'DimAgent.csv')

        Mock Get-SnExcludedCompanies -ModuleName SnMetrics -MockWith {
            [pscustomobject]@{ Companies = @(); Clause = ''; Path = 'x' }
        }
        Mock Get-SnAggregateCount -ModuleName SnMetrics -MockWith { return 100 }

        $asOf = [datetime]::SpecifyKind([datetime]'2026-12-16 12:00:00', 'Utc')
        $summary = Invoke-SnReconciliation -Settings $script:TestSettings `
            -Credential $script:TestCredential -DataRoot $script:TempRoot `
            -MonthCount 1 -AsOfUtc $asOf

        $summary.HasFailures | Should -BeTrue
        $summary.FailCount | Should -BeGreaterThan 0
    }

    It 'throws when FactTicket.csv is missing' {
        Mock Get-SnExcludedCompanies -ModuleName SnMetrics -MockWith {
            throw 'should not reach excluded companies'
        }

        { Invoke-SnReconciliation -Settings $script:TestSettings `
                -Credential $script:TestCredential -DataRoot $script:TempRoot } |
            Should -Throw -ExpectedMessage '*FactTicket.csv*'
    }

    It 'uses ListDo counts when AuthMode=Browser without Credential' {
        $fact = @(
            [pscustomobject]@{
                TicketKey = 'i1'; TicketType = 'Incident'; Priority = '2'; IsResolved = '1'
                ResolveMin = '30'; CompanyName = 'Acme'; OpenedDate = '2026-06-15'
                EndDate = '2026-06-20'; ResolvedByKey = 'agent1'
            }
        )
        Export-SnCsv -InputObject $fact -Path (Join-Path $script:TempRoot 'curated' 'FactTicket.csv')
        Export-SnCsv -InputObject @(
            [pscustomobject]@{ AgentKey = 'agent1'; AgentName = 'A One' }
        ) -Path (Join-Path $script:TempRoot 'curated' 'DimAgent.csv')

        $browserSettings = [pscustomobject]@{
            InstanceUrl            = 'https://example.service-now.com'
            ServiceOfferingName    = 'AAES North America User IT Workplace'
            CompanyExcludePrefix   = 'BSI'
            AuthMode               = 'Browser'
            CsvDownloadTimeoutSec  = 30
            RequestTimeoutSec      = 30
            MaxRetries             = 2
            CredentialTarget       = 'unused'
            DataRoot               = './data'
        }

        Mock Request-SnChromeLogin -ModuleName SnMetrics -MockWith {
            [pscustomobject]@{ ProfileDirectory = 'C:\fake\profile'; PortalUrl = 'https://example/sp' }
        }
        Mock Get-SnChromeLoginProfileDirectory -ModuleName SnMetrics -MockWith { 'C:\fake\profile' }
        Mock Get-SnExcludedCompanies -ModuleName SnMetrics -MockWith {
            [pscustomobject]@{ Companies = @(); Clause = '^company.nameNOT LIKEBSI%^ORcompanyISEMPTY'; Path = 'x' }
        }
        Mock Get-SnListDoCount -ModuleName SnMetrics -MockWith {
            param($Table, $Query)
            if ($Query -match '2026-06-01' -and $Query -match '2026-07-01' -and $Table -eq 'incident') {
                return 1
            }
            return 0
        }
        Mock Get-SnAggregateCount -ModuleName SnMetrics -MockWith {
            throw 'Aggregate should not be called on ListDo path'
        }

        $asOf = [datetime]::SpecifyKind([datetime]'2026-12-16 12:00:00', 'Utc')
        $summary = Invoke-SnReconciliation -Settings $browserSettings `
            -DataRoot $script:TempRoot -MonthCount 1 -AsOfUtc $asOf -SkipChromeLoginPrompt

        $summary.Transport | Should -Be 'ListDo'
        $summary.HasFailures | Should -BeFalse
        Should -Invoke Get-SnListDoCount -ModuleName SnMetrics -Times 4
        Should -Invoke Get-SnAggregateCount -ModuleName SnMetrics -Times 0
    }
}
