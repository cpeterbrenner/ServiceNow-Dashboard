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
        PageSize          = 2
        MaxRetries        = 5
        RequestTimeoutSec = 30
        CredentialTarget  = 'ServiceNow-HelpDeskMetrics-Test'
    }
}

Describe 'Get-SnTableRecords pagination' {
    BeforeEach {
        Mock Write-SnLog { } -ModuleName SnMetrics
        Mock Start-Sleep { } -ModuleName SnMetrics
    }

    It 'pages three times using Link rel=next then stops' {
        InModuleScope SnMetrics -Parameters @{
            Cred     = $script:TestCredential
            Settings = $script:TestSettings
        } {
            param($Cred, $Settings)

            $global:SnTestIrmCall = 0
            Mock Write-SnLog { }
            Mock Start-Sleep { }
            Mock Invoke-RestMethod {
                $global:SnTestIrmCall++
                $n = $global:SnTestIrmCall
                $headers = @{}
                if ($n -eq 1) {
                    $headers['X-Total-Count'] = '5'
                    $headers['Link'] = '<https://example.service-now.com/api/now/table/incident?sysparm_offset=2>;rel="next"'
                }
                elseif ($n -eq 2) {
                    $headers['Link'] = '<https://example.service-now.com/api/now/table/incident?sysparm_offset=4>;rel="next"'
                }
                else {
                    $headers['Link'] = '<https://example.service-now.com/api/now/table/incident?sysparm_offset=0>;rel="first"'
                }

                $script:SnIrmTestStatusCode = 200
                $script:SnIrmTestHeaders = $headers

                $rows = switch ($n) {
                    1 { @([pscustomobject]@{ sys_id = 'a' }, [pscustomobject]@{ sys_id = 'b' }) }
                    2 { @([pscustomobject]@{ sys_id = 'c' }, [pscustomobject]@{ sys_id = 'd' }) }
                    3 { @([pscustomobject]@{ sys_id = 'e' }) }
                }

                return [pscustomobject]@{ result = $rows }
            }

            $rows = Get-SnTableRecords -Table incident -Query 'active=true' -Fields 'sys_id' `
                -Settings $Settings -Credential $Cred -PageSize 2

            $rows.Count | Should -Be 5
            $global:SnTestIrmCall | Should -Be 3
            ($rows | ForEach-Object { $_.sys_id }) | Should -Be @('a', 'b', 'c', 'd', 'e')
        }
    }

    It 'continues when a short page still has Link rel=next' {
        InModuleScope SnMetrics -Parameters @{
            Cred     = $script:TestCredential
            Settings = $script:TestSettings
        } {
            param($Cred, $Settings)

            $global:SnTestIrmCall = 0
            Mock Write-SnLog { }
            Mock Start-Sleep { }
            Mock Invoke-RestMethod {
                $global:SnTestIrmCall++
                $n = $global:SnTestIrmCall
                $headers = @{}
                if ($n -eq 1) {
                    $headers['X-Total-Count'] = '3'
                    $headers['Link'] = '<https://example.service-now.com/api/now/table/incident?sysparm_offset=2>;rel="next"'
                    $body = [pscustomobject]@{ result = @([pscustomobject]@{ sys_id = 'only-one' }) }
                }
                else {
                    $headers['Link'] = ''
                    $body = [pscustomobject]@{ result = @([pscustomobject]@{ sys_id = 'page2a' }, [pscustomobject]@{ sys_id = 'page2b' }) }
                }

                $script:SnIrmTestStatusCode = 200
                $script:SnIrmTestHeaders = $headers
                return $body
            }

            $rows = Get-SnTableRecords -Table incident -Query 'active=true' -Fields 'sys_id' `
                -Settings $Settings -Credential $Cred -PageSize 2

            $rows.Count | Should -Be 3
            $global:SnTestIrmCall | Should -Be 2
            $rows[0].sys_id | Should -Be 'only-one'
        }
    }
}
