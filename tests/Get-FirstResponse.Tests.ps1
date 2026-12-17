#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
    $script:Settings = [pscustomobject]@{ TimeZoneId = 'Eastern Standard Time' }
    $script:Order = @('comment', 'state_change', 'resolution')
    $script:Map = @{ 'agent1' = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' }
}

Describe 'Get-FirstResponse' {
    It 'prefers chronologically earliest among available sources' {
        $result = Get-FirstResponse -TicketSysId 't1' -TicketType Incident -CallerUserName 'caller1' `
            -OpenedAtUtc ([datetime]::Parse('2026-06-01T12:00:00Z').ToUniversalTime()) `
            -ResolutionAtUtc ([datetime]::Parse('2026-06-01T18:00:00Z').ToUniversalTime()) `
            -ResolutionByKey 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' `
            -JournalComments @(
                [pscustomobject]@{
                    element_id      = 't1'
                    sys_created_on  = '2026-06-01 14:00:00'
                    sys_created_by  = 'agent1'
                }
            ) `
            -StateChanges @(
                [pscustomobject]@{
                    documentkey    = 't1'
                    oldvalue       = '1'
                    newvalue       = '2'
                    sys_created_on = '2026-06-01 13:00:00'
                    user           = 'agent1'
                }
            ) `
            -SourceOrder $script:Order -UserNameToSysId $script:Map -Settings $script:Settings

        $result.FirstResponseSource | Should -Be 'state_change'
        $result.FirstResponderKey | Should -Be 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
    }

    It 'ignores comments authored by the caller' {
        $result = Get-FirstResponse -TicketSysId 't1' -TicketType Incident -CallerUserName 'caller1' `
            -ResolutionAtUtc ([datetime]::Parse('2026-06-01T18:00:00Z').ToUniversalTime()) `
            -ResolutionByKey 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' `
            -JournalComments @(
                [pscustomobject]@{
                    element_id     = 't1'
                    sys_created_on = '2026-06-01 12:05:00'
                    sys_created_by = 'caller1'
                }
            ) `
            -StateChanges @() `
            -SourceOrder $script:Order -UserNameToSysId $script:Map -Settings $script:Settings

        $result.FirstResponseSource | Should -Be 'resolution'
    }

    It 'falls back to resolution when no comment or state change' {
        $result = Get-FirstResponse -TicketSysId 't1' -TicketType Request -CallerUserName 'req1' `
            -ResolutionAtUtc ([datetime]::Parse('2026-06-01T18:00:00Z').ToUniversalTime()) `
            -ResolutionByKey 'cccccccccccccccccccccccccccccccc' `
            -JournalComments @() -StateChanges @() `
            -SourceOrder $script:Order -UserNameToSysId $script:Map -Settings $script:Settings

        $result.FirstResponseSource | Should -Be 'resolution'
        $result.FirstResponderKey | Should -Be 'cccccccccccccccccccccccccccccccc'
    }

    It 'returns blanks when no candidates exist' {
        $result = Get-FirstResponse -TicketSysId 't1' -TicketType Incident `
            -JournalComments @() -StateChanges @() `
            -SourceOrder $script:Order -UserNameToSysId $script:Map -Settings $script:Settings

        $result.FirstResponseSource | Should -Be $null
        $result.FirstResponseAtUtc | Should -Be $null
    }
}
