#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
    $script:Settings = [pscustomobject]@{ TimeZoneId = 'Eastern Standard Time' }
    $script:Dim = New-SnDimDate -Holidays @() -Settings $script:Settings `
        -AsOfUtc ([datetime]::Parse('2026-06-15T12:00:00Z').ToUniversalTime())
    $script:Index = @{}
    foreach ($d in $script:Dim) { $script:Index[[string]$d.Date] = [int]$d.BusinessDayIndex }
}

Describe 'Get-TicketStatusFlags' {
    It 'resolves incident state 6 with resolved_at' {
        $resolved = [datetime]::Parse('2026-06-02T15:00:00Z').ToUniversalTime()
        $r = Get-TicketStatusFlags -TicketType Incident -State '6' -ResolvedAtUtc $resolved `
            -Settings $script:Settings -DateIndex $script:Index
        $r.IsResolved | Should -Be 1
        $r.IsOpen | Should -Be 0
    }

    It 'does not resolve incident state 6 without resolved_at' {
        $r = Get-TicketStatusFlags -TicketType Incident -State '6' -ResolvedAtUtc $null `
            -Settings $script:Settings
        $r.IsResolved | Should -Be 0
        $r.IsOpen | Should -Be 1
    }

    It 'flags cancelled, on-hold, and request closed states' {
        (Get-TicketStatusFlags -TicketType Incident -State '8' -Settings $script:Settings).IsCancelled |
            Should -Be 1
        (Get-TicketStatusFlags -TicketType Incident -State '3' -Settings $script:Settings).IsOnHold |
            Should -Be 1
        (Get-TicketStatusFlags -TicketType Request -State '3' -Settings $script:Settings).IsResolved |
            Should -Be 1
        (Get-TicketStatusFlags -TicketType Request -State '4' -Settings $script:Settings).IsCancelled |
            Should -Be 1
        (Get-TicketStatusFlags -TicketType Request -State '-5' -Settings $script:Settings).IsOnHold |
            Should -Be 1
    }

    It 'accepts list.do display labels for resolved and on-hold' {
        $resolved = [datetime]::Parse('2026-06-02T15:00:00Z').ToUniversalTime()
        (Get-TicketStatusFlags -TicketType Incident -State 'Closed' -ResolvedAtUtc $resolved `
            -Settings $script:Settings).IsResolved | Should -Be 1
        (Get-TicketStatusFlags -TicketType Incident -State 'Waiting for response' `
            -Settings $script:Settings).IsOnHold | Should -Be 1
        (Get-TicketStatusFlags -TicketType Request -State 'Closed Complete' `
            -Settings $script:Settings).IsResolved | Should -Be 1
        (Get-TicketStatusFlags -TicketType Request -State 'Closed Incomplete' `
            -Settings $script:Settings).IsCancelled | Should -Be 1
        (Get-TicketStatusFlags -TicketType Request -State 'Fulfilled' `
            -Settings $script:Settings).IsResolved | Should -Be 1
    }

    It 'computes BusinessDaysSinceUpdate from DimDate index' {
        $tz = [TimeZoneInfo]::FindSystemTimeZoneById('Eastern Standard Time')
        $updatedLocal = [datetime]::SpecifyKind([datetime]::Parse('2026-06-01 12:00:00'), 'Unspecified')
        $updatedUtc = [TimeZoneInfo]::ConvertTimeToUtc($updatedLocal, $tz)
        $asOfLocal = [datetime]::SpecifyKind([datetime]::Parse('2026-06-03 12:00:00'), 'Unspecified')
        $asOfUtc = [TimeZoneInfo]::ConvertTimeToUtc($asOfLocal, $tz)

        $r = Get-TicketStatusFlags -TicketType Incident -State '2' -LastUpdateUtc $updatedUtc `
            -AsOfUtc $asOfUtc -DateIndex $script:Index -Settings $script:Settings
        $r.BusinessDaysSinceUpdate | Should -Be 2
    }
}
