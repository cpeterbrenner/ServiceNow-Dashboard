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
        InstanceUrl       = 'https://example.service-now.com'
        PageSize          = 1000
        MaxRetries        = 5
        RequestTimeoutSec = 30
        CredentialTarget  = 'ServiceNow-HelpDeskMetrics-Test'
    }
}

Describe 'Get-SnRecordsByIdBatch' {
    BeforeEach {
        Mock Write-SnLog { } -ModuleName SnMetrics
    }

    It 'returns empty when Ids is empty' {
        Mock Get-SnTableRecords { throw 'should not query' } -ModuleName SnMetrics

        $rows = Get-SnRecordsByIdBatch -Table sc_task -IdField request_item -Ids @() `
            -Settings $script:TestSettings -Credential $script:TestCredential

        @($rows).Count | Should -Be 0
        Should -Invoke Get-SnTableRecords -ModuleName SnMetrics -Times 0
    }

    It 'splits Ids into batches of 100' {
        $ids = 1..250 | ForEach-Object { '{0:x32}' -f $_ }
        $script:queries = [System.Collections.Generic.List[string]]::new()

        Mock Get-SnTableRecords -ModuleName SnMetrics -MockWith {
            $script:queries.Add($Query)
            return @([pscustomobject]@{ sys_id = 'row' })
        }

        $null = Get-SnRecordsByIdBatch -Table sc_task -IdField request_item -Ids $ids `
            -ExtraQuery 'state!=1' -Fields 'sys_id,request_item' `
            -Settings $script:TestSettings -Credential $script:TestCredential

        $script:queries.Count | Should -Be 3
        ($script:queries[0] -split 'IN')[1].Split(',')[0..99].Count | Should -Be 100
        $script:queries[0] | Should -Match '\^state!=1$'
        ($script:queries[2] -split 'IN')[1].Split(',').Count | Should -Be 50
    }
}
