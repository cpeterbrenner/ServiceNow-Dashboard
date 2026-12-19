#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Get-SnCallerDisplayName' {
    It 'prefers caller_id.name on incidents' {
        $row = [pscustomobject]@{
            'caller_id.name' = 'Jane Doe'
            caller_id        = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
        }
        Get-SnCallerDisplayName -Row $row -TicketType Incident | Should -Be 'Jane Doe'
    }

    It 'uses list.do caller_id display name when .name is missing' {
        $row = [pscustomobject]@{ caller_id = 'Jane Doe' }
        Get-SnCallerDisplayName -Row $row -TicketType Incident | Should -Be 'Jane Doe'
    }

    It 'returns null when caller_id is a sys_id and .name is missing' {
        $row = [pscustomobject]@{ caller_id = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' }
        Get-SnCallerDisplayName -Row $row -TicketType Incident | Should -BeNullOrEmpty
    }

    It 'prefers requested_for.name on requests' {
        $row = [pscustomobject]@{
            'requested_for.name' = 'Alex VIP'
            requested_for        = 'cccccccccccccccccccccccccccccccc'
        }
        Get-SnCallerDisplayName -Row $row -TicketType Request | Should -Be 'Alex VIP'
    }

    It 'strips an inactive suffix' {
        $row = [pscustomobject]@{ 'caller_id.name' = 'Jane Doe (inactive)' }
        Get-SnCallerDisplayName -Row $row -TicketType Incident | Should -Be 'Jane Doe'
    }
}
