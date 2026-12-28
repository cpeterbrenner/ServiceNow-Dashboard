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
        InstanceUrl           = 'https://example.service-now.com'
        ServiceOfferingName   = 'AAES North America User IT Workplace'
        CompanyExcludePrefix  = 'BSI'
        CompanyExcludeContains = @('M.C.F. Equipment')
        PageSize              = 1000
        MaxRetries            = 5
        RequestTimeoutSec     = 30
        CredentialTarget      = 'ServiceNow-HelpDeskMetrics-Test'
    }

    function New-StoredIncident {
        param(
            [string]$SysId = 'inc-missing',
            [string]$Number = 'INC3384276',
            [string]$State = 'Work in progress'
        )
        [pscustomobject]@{
            sys_id                 = $SysId
            number                 = $Number
            state                  = $State
            active                 = 'true'
            opened_at              = '2026-10-30 14:43:23'
            sys_updated_on         = '2026-12-10 12:33:39'
            'service_offering.name' = 'AAES North America User IT Workplace'
            'company.name'         = 'SKIDATA US'
            'opened_by.name'       = 'Brenda Shively'
            short_description      = 'Microsoft Bookings is returning all invites'
            resolved_at            = ''
            closed_at              = ''
        }
    }
}

Describe 'ConvertTo-SnTicketStateLabel' {
    It 'maps incident and request closed codes to list labels' {
        ConvertTo-SnTicketStateLabel -TicketType Incident -State '7' | Should -Be 'Closed'
        ConvertTo-SnTicketStateLabel -TicketType Incident -State '6' | Should -Be 'Resolved'
        ConvertTo-SnTicketStateLabel -TicketType Request -State '3' | Should -Be 'Closed Complete'
        ConvertTo-SnTicketStateLabel -TicketType Incident -State 'Work in progress' | Should -Be 'Work in progress'
    }
}

Describe 'Update-SnMissingOpenTickets' {
    BeforeEach {
        Mock Write-SnLog { } -ModuleName SnMetrics
        Mock Get-SnAggregateCount { 100 } -ModuleName SnMetrics
    }

    It 'does nothing for Incremental mode' {
        Mock Get-SnRecordsByIdBatch { throw 'lookup should not run' } -ModuleName SnMetrics

        $result = Update-SnMissingOpenTickets -Mode Incremental -Table incident `
            -StoredRows @(New-StoredIncident) -DownloadedSysIds @() -DownloadCount 100 `
            -Query 'service_offering.name=AAES North America User IT Workplace' `
            -Settings $script:TestSettings -Credential $script:TestCredential

        @($result.RowsToMerge).Count | Should -Be 0
        @($result.DropSysIds).Count | Should -Be 0
        Should -Invoke Get-SnRecordsByIdBatch -ModuleName SnMetrics -Times 0
        Should -Invoke Get-SnAggregateCount -ModuleName SnMetrics -Times 0
    }

    It 'ignores a stored open ticket that was in the download before the company drop' {
        Mock Get-SnRecordsByIdBatch { throw 'lookup should not run' } -ModuleName SnMetrics

        $result = Update-SnMissingOpenTickets -Mode Full -Table incident `
            -StoredRows @(New-StoredIncident) -DownloadedSysIds @('inc-missing') -DownloadCount 100 `
            -Query 'service_offering.name=AAES North America User IT Workplace' `
            -Settings $script:TestSettings -Credential $script:TestCredential

        @($result.RowsToMerge).Count | Should -Be 0
        @($result.DropSysIds).Count | Should -Be 0
        Should -Invoke Get-SnAggregateCount -ModuleName SnMetrics -Times 0
    }

    It 'keeps the stored row when the full download looks short' {
        Mock Get-SnAggregateCount { 200 } -ModuleName SnMetrics
        Mock Get-SnRecordsByIdBatch { throw 'lookup should not run' } -ModuleName SnMetrics

        $result = Update-SnMissingOpenTickets -Mode Full -Table incident `
            -StoredRows @(New-StoredIncident) -DownloadedSysIds @('other') -DownloadCount 100 `
            -Query 'service_offering.name=AAES North America User IT Workplace' `
            -Settings $script:TestSettings -Credential $script:TestCredential

        $result.Skipped | Should -BeTrue
        @($result.RowsToMerge).Count | Should -Be 0
        @($result.DropSysIds).Count | Should -Be 0
        Should -Invoke Get-SnRecordsByIdBatch -ModuleName SnMetrics -Times 0
    }

    It 'keeps the stored row when the full-query count cannot be read' {
        Mock Get-SnAggregateCount { throw 'count unavailable' } -ModuleName SnMetrics
        Mock Get-SnRecordsByIdBatch { throw 'lookup should not run' } -ModuleName SnMetrics

        $result = Update-SnMissingOpenTickets -Mode Full -Table incident `
            -StoredRows @(New-StoredIncident) -DownloadedSysIds @('other') -DownloadCount 100 `
            -Query 'service_offering.name=AAES North America User IT Workplace' `
            -Settings $script:TestSettings -Credential $script:TestCredential

        $result.Skipped | Should -BeTrue
        @($result.DropSysIds).Count | Should -Be 0
    }

    It 'keeps the stored row when no session or credential is available' {
        Mock Get-SnAggregateCount { throw 'count should not run' } -ModuleName SnMetrics

        $result = Update-SnMissingOpenTickets -Mode Full -Table incident `
            -StoredRows @(New-StoredIncident) -DownloadedSysIds @('other') -DownloadCount 100 `
            -Query 'service_offering.name=AAES North America User IT Workplace' `
            -Settings $script:TestSettings

        $result.Skipped | Should -BeTrue
        @($result.RowsToMerge).Count | Should -Be 0
        @($result.DropSysIds).Count | Should -Be 0
    }

    It 'merges a closed looked-up row and stores the Closed label' {
        Mock Get-SnRecordsByIdBatch {
            @(
                [pscustomobject]@{
                    sys_id                  = 'inc-missing'
                    number                  = 'INC3384276'
                    state                   = '7'
                    active                  = 'false'
                    resolved_at             = '2026-12-21 15:00:00'
                    closed_at               = '2026-12-21 16:00:00'
                    sys_updated_on          = '2026-12-21 16:00:00'
                    'service_offering.name' = 'AAES North America User IT Workplace'
                    'company.name'          = 'SKIDATA US'
                    'opened_by.name'        = 'Brenda Shively'
                    short_description       = 'Microsoft Bookings is returning all invites'
                }
            )
        } -ModuleName SnMetrics

        $result = Update-SnMissingOpenTickets -Mode Full -Table incident `
            -StoredRows @(New-StoredIncident) -DownloadedSysIds @('other') -DownloadCount 100 `
            -Query 'service_offering.name=AAES North America User IT Workplace' `
            -Settings $script:TestSettings -Credential $script:TestCredential

        @($result.DropSysIds).Count | Should -Be 0
        @($result.RowsToMerge).Count | Should -Be 1
        $result.RowsToMerge[0].state | Should -Be 'Closed'
        $result.RowsToMerge[0].resolved_at | Should -Be '2026-12-21 15:00:00'
    }

    It 'drops a ticket whose lookup shows a different offering' {
        Mock Get-SnRecordsByIdBatch {
            @(
                [pscustomobject]@{
                    sys_id                  = 'inc-missing'
                    number                  = 'INC3384276'
                    state                   = '2'
                    'service_offering.name' = 'Some Other Offering'
                    'company.name'          = 'SKIDATA US'
                    'opened_by.name'        = 'Brenda Shively'
                    short_description       = 'Microsoft Bookings is returning all invites'
                }
            )
        } -ModuleName SnMetrics

        $result = Update-SnMissingOpenTickets -Mode Full -Table incident `
            -StoredRows @(New-StoredIncident) -DownloadedSysIds @('other') -DownloadCount 100 `
            -Query 'service_offering.name=AAES North America User IT Workplace' `
            -Settings $script:TestSettings -Credential $script:TestCredential

        @($result.RowsToMerge).Count | Should -Be 0
        @($result.DropSysIds) | Should -Be @('inc-missing')
    }

    It 'drops a ticket the lookup no longer returns' {
        Mock Get-SnRecordsByIdBatch { @() } -ModuleName SnMetrics

        $result = Update-SnMissingOpenTickets -Mode Full -Table incident `
            -StoredRows @(New-StoredIncident) -DownloadedSysIds @('other') -DownloadCount 100 `
            -Query 'service_offering.name=AAES North America User IT Workplace' `
            -Settings $script:TestSettings -Credential $script:TestCredential

        @($result.DropSysIds) | Should -Be @('inc-missing')
    }

    It 'updates and does not drop a ticket that is still open and in scope' {
        Mock Get-SnRecordsByIdBatch {
            @(
                [pscustomobject]@{
                    sys_id                  = 'inc-missing'
                    number                  = 'INC3384276'
                    state                   = 'Work in progress'
                    sys_updated_on          = '2026-12-22 10:00:00'
                    'service_offering.name' = 'AAES North America User IT Workplace'
                    'company.name'          = 'SKIDATA US'
                    'opened_by.name'        = 'Brenda Shively'
                    short_description       = 'Microsoft Bookings is returning all invites'
                }
            )
        } -ModuleName SnMetrics

        $result = Update-SnMissingOpenTickets -Mode Full -Table incident `
            -StoredRows @(New-StoredIncident) -DownloadedSysIds @('other') -DownloadCount 100 `
            -Query 'service_offering.name=AAES North America User IT Workplace' `
            -Settings $script:TestSettings -Credential $script:TestCredential

        @($result.DropSysIds).Count | Should -Be 0
        @($result.RowsToMerge).Count | Should -Be 1
        $result.RowsToMerge[0].sys_updated_on | Should -Be '2026-12-22 10:00:00'
    }

    It 'keeps the stored row when the lookup fails' {
        Mock Get-SnRecordsByIdBatch { throw 'lookup failed' } -ModuleName SnMetrics

        $result = Update-SnMissingOpenTickets -Mode Full -Table incident `
            -StoredRows @(New-StoredIncident) -DownloadedSysIds @('other') -DownloadCount 100 `
            -Query 'service_offering.name=AAES North America User IT Workplace' `
            -Settings $script:TestSettings -Credential $script:TestCredential

        $result.Skipped | Should -BeTrue
        @($result.RowsToMerge).Count | Should -Be 0
        @($result.DropSysIds).Count | Should -Be 0
    }

    It 'drops an excluded company and a Guest Guest ticket without the keep phrase' {
        Mock Get-SnRecordsByIdBatch {
            @(
                [pscustomobject]@{
                    sys_id                  = 'inc-company'
                    number                  = 'INCCOMP'
                    state                   = '7'
                    'service_offering.name' = 'AAES North America User IT Workplace'
                    'company.name'          = 'BSI Holdings'
                    'opened_by.name'        = 'Agent One'
                    short_description       = 'VPN'
                }
                [pscustomobject]@{
                    sys_id                  = 'inc-guest'
                    number                  = 'INCGUEST'
                    state                   = '2'
                    'service_offering.name' = 'AAES North America User IT Workplace'
                    'company.name'          = ''
                    'opened_by.name'        = 'Guest Guest'
                    short_description       = 'Laptop'
                }
            )
        } -ModuleName SnMetrics

        $stored = @(
            (New-StoredIncident -SysId 'inc-company' -Number 'INCCOMP')
            (New-StoredIncident -SysId 'inc-guest' -Number 'INCGUEST')
        )

        $result = Update-SnMissingOpenTickets -Mode Full -Table incident `
            -StoredRows $stored -DownloadedSysIds @('other') -DownloadCount 100 `
            -Query 'service_offering.name=AAES North America User IT Workplace' `
            -Settings $script:TestSettings -Credential $script:TestCredential `
            -OpenedByExcludeName 'Guest Guest' -KeepShortDescription 'BSP New Hire Equipment Request'

        @($result.RowsToMerge).Count | Should -Be 0
        @($result.DropSysIds) | Should -Contain 'inc-company'
        @($result.DropSysIds) | Should -Contain 'inc-guest'
    }
}
