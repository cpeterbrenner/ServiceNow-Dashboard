#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Test-FactTicketDataQuality' {
    It 'PASSes clean FactTicket rows' {
        $rows = @(
            [pscustomobject]@{
                TicketKey = 'a'; IsResolved = '1'; ResolveMin = '10'; Priority = '2'
                CompanyName = 'Acme'; ResolvedByKey = 'agent1'
            }
            [pscustomobject]@{
                TicketKey = 'b'; IsResolved = '0'; ResolveMin = ''; Priority = '3'
                CompanyName = ''; ResolvedByKey = ''
            }
        )
        $dq = @(Test-FactTicketDataQuality -FactTickets $rows -CompanyExcludePrefix 'BSI' `
                -RosterAgentKeys @('agent1'))
        @($dq | Where-Object { $_.Status -eq 'FAIL' }).Count | Should -Be 0
        ($dq | Where-Object { $_.CheckName -eq 'ResolverNotOnRoster' }).Status | Should -Be 'PASS'
    }

    It 'FAILs on duplicate TicketKey' {
        $rows = @(
            [pscustomobject]@{ TicketKey = 'dup'; IsResolved = '0'; ResolveMin = ''; Priority = '1'; CompanyName = ''; ResolvedByKey = '' }
            [pscustomobject]@{ TicketKey = 'dup'; IsResolved = '0'; ResolveMin = ''; Priority = '1'; CompanyName = ''; ResolvedByKey = '' }
        )
        $dq = @(Test-FactTicketDataQuality -FactTickets $rows -CompanyExcludePrefix 'BSI' -RosterAgentKeys @())
        ($dq | Where-Object { $_.CheckName -eq 'DuplicateTicketKey' }).Status | Should -Be 'FAIL'
        ($dq | Where-Object { $_.CheckName -eq 'DuplicateTicketKey' }).FactCount | Should -Be 1
    }

    It 'FAILs on resolved null ResolveMin, negative ResolveMin, bad priority, and BSI company' {
        $rows = @(
            [pscustomobject]@{ TicketKey = '1'; IsResolved = '1'; ResolveMin = ''; Priority = '2'; CompanyName = 'Ok'; ResolvedByKey = '' }
            [pscustomobject]@{ TicketKey = '2'; IsResolved = '1'; ResolveMin = '-5'; Priority = '2'; CompanyName = 'Ok'; ResolvedByKey = '' }
            [pscustomobject]@{ TicketKey = '3'; IsResolved = '0'; ResolveMin = ''; Priority = '9'; CompanyName = 'Ok'; ResolvedByKey = '' }
            [pscustomobject]@{ TicketKey = '4'; IsResolved = '0'; ResolveMin = ''; Priority = '1'; CompanyName = 'BSI Corp'; ResolvedByKey = '' }
        )
        $dq = @(Test-FactTicketDataQuality -FactTickets $rows -CompanyExcludePrefix 'BSI' -RosterAgentKeys @())
        ($dq | Where-Object { $_.CheckName -eq 'ResolvedNullResolveMin' }).Status | Should -Be 'FAIL'
        ($dq | Where-Object { $_.CheckName -eq 'NegativeResolveMin' }).Status | Should -Be 'FAIL'
        ($dq | Where-Object { $_.CheckName -eq 'PriorityOutOfRange' }).Status | Should -Be 'FAIL'
        ($dq | Where-Object { $_.CheckName -eq 'CompanyExcludePrefix' }).Status | Should -Be 'FAIL'
    }

    It 'FAILs when CompanyName contains M.C.F. Equipment' {
        $rows = @(
            [pscustomobject]@{ TicketKey = '5'; IsResolved = '0'; ResolveMin = ''; Priority = '1'; CompanyName = 'North M.C.F. Equipment LLC'; ResolvedByKey = '' }
        )
        $dq = @(Test-FactTicketDataQuality -FactTickets $rows -CompanyExcludePrefix 'BSI' `
                -CompanyExcludeContains @('M.C.F. Equipment') -RosterAgentKeys @())
        ($dq | Where-Object { $_.CheckName -eq 'CompanyExcludePrefix' }).Status | Should -Be 'FAIL'
    }

    It 'FAILs when CompanyName contains SDA Sales US' {
        $rows = @(
            [pscustomobject]@{ TicketKey = '6'; IsResolved = '0'; ResolveMin = ''; Priority = '1'; CompanyName = 'SDA Sales US'; ResolvedByKey = '' }
        )
        $dq = @(Test-FactTicketDataQuality -FactTickets $rows -CompanyExcludePrefix 'BSI' `
                -CompanyExcludeContains @('SDA Sales US') -RosterAgentKeys @())
        ($dq | Where-Object { $_.CheckName -eq 'CompanyExcludePrefix' }).Status | Should -Be 'FAIL'
    }

    It 'counts non-roster resolver as INFO without FAIL' {
        $rows = @(
            [pscustomobject]@{
                TicketKey = 'x'; IsResolved = '1'; ResolveMin = '12'; Priority = '1'
                CompanyName = 'Acme'; ResolvedByKey = 'outsider'
            }
        )
        $dq = @(Test-FactTicketDataQuality -FactTickets $rows -CompanyExcludePrefix 'BSI' `
                -RosterAgentKeys @('agent1'))
        $info = $dq | Where-Object { $_.CheckName -eq 'ResolverNotOnRoster' }
        $info.Status | Should -Be 'INFO'
        $info.FactCount | Should -Be 1
        @($dq | Where-Object { $_.Status -eq 'FAIL' }).Count | Should -Be 0
    }
}
