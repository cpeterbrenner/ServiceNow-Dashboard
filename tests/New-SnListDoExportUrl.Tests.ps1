#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $modulePath = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
    Import-Module $modulePath -Force
}

Describe 'New-SnListDoExportUrl' {
    It 'builds incident list.do CSV URL with escaped query and fields' {
        $url = New-SnListDoExportUrl `
            -InstanceUrl 'https://example.service-now.com/' `
            -Table incident `
            -Query 'service_offering.name=AAES North American IT Workspace^active=true' `
            -Fields 'sys_id,number,opened_at'

        $url | Should -Match '^https://example\.service-now\.com/incident_list\.do\?CSV&'
        $url | Should -Match 'sysparm_query='
        $url | Should -Match 'sysparm_fields=sys_id,number,opened_at'
        $encoded = [uri]::EscapeDataString('service_offering.name=AAES North American IT Workspace^active=true^ORDERBYsys_id')
        $url.Contains($encoded) | Should -BeTrue
    }

    It 'builds sc_req_item list.do URL' {
        $url = New-SnListDoExportUrl `
            -InstanceUrl 'https://example.service-now.com' `
            -Table sc_req_item `
            -Query 'active=true' `
            -Fields @('sys_id', 'number')

        $url | Should -Be (
            'https://example.service-now.com/sc_req_item_list.do?CSV&' +
            'sysparm_query=' + [uri]::EscapeDataString('active=true^ORDERBYsys_id') +
            '&sysparm_fields=sys_id,number'
        )
    }

    It 'does not duplicate ORDERBY when already present' {
        $url = New-SnListDoExportUrl `
            -InstanceUrl 'https://example.service-now.com' `
            -Table incident `
            -Query 'active=true^ORDERBYnumber' `
            -Fields 'sys_id'

        $encoded = [uri]::EscapeDataString('active=true^ORDERBYnumber')
        $url.Contains($encoded) | Should -BeTrue
        $url.Contains('ORDERBYsys_id') | Should -BeFalse
    }

    It 'throws when InstanceUrl is a placeholder' {
        { New-SnListDoExportUrl -InstanceUrl 'https://<instance>.service-now.com' `
                -Table incident -Query 'active=true' -Fields 'sys_id' } |
            Should -Throw -ExpectedMessage '*InstanceUrl*'
    }
}
