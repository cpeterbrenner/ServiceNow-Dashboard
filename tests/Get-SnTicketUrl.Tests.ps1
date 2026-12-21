#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Get-SnTicketUrl' {
    It 'builds an incident nav_to URL from the instance, type, and sys_id' {
        $url = Get-SnTicketUrl -InstanceUrl 'https://example.service-now.com' -TicketType Incident -TicketKey 'abc123'
        $url | Should -Be 'https://example.service-now.com/nav_to.do?uri=incident.do%3Fsys_id%3Dabc123'
    }

    It 'builds a requested-item nav_to URL' {
        $url = Get-SnTicketUrl -InstanceUrl 'https://example.service-now.com/' -TicketType Request -TicketKey 'ritm1'
        $url | Should -Be 'https://example.service-now.com/nav_to.do?uri=sc_req_item.do%3Fsys_id%3Dritm1'
    }

    It 'rejects a relative instance URL' {
        { Get-SnTicketUrl -InstanceUrl 'example.service-now.com' -TicketType Incident -TicketKey 'abc123' } |
            Should -Throw '*absolute http or https*'
    }
}
