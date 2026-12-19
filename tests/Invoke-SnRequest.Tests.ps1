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
}

Describe 'Invoke-SnRequest retry behavior' {
    BeforeEach {
        Mock Write-SnLog { } -ModuleName SnMetrics
        Mock Start-Sleep { } -ModuleName SnMetrics
    }

    It 'waits Retry-After on HTTP 429 then succeeds' {
        InModuleScope SnMetrics -Parameters @{ Cred = $script:TestCredential } {
            param($Cred)

            $global:SnTestIrmCall = 0
            Mock Start-Sleep { param($Seconds) $global:SnTestSlept = $Seconds }
            Mock Invoke-RestMethod {
                $global:SnTestIrmCall++
                if ($global:SnTestIrmCall -eq 1) {
                    $script:SnIrmTestStatusCode = 429
                    $script:SnIrmTestHeaders = @{
                        'Retry-After'      = '7'
                        'X-RateLimit-Rule' = 'inbound_api_limit'
                    }
                    return [pscustomobject]@{ error = [pscustomobject]@{ message = 'rate limited' } }
                }

                $script:SnIrmTestStatusCode = 200
                $script:SnIrmTestHeaders = @{}
                return [pscustomobject]@{ result = @([pscustomobject]@{ sys_id = 'ok' }) }
            }

            $result = Invoke-SnRequest -Uri 'https://example.service-now.com/api/now/table/incident' `
                -Credential $Cred -TimeoutSec 30 -MaxRetries 5

            $result.StatusCode | Should -Be 200
            $global:SnTestIrmCall | Should -Be 2
            $global:SnTestSlept | Should -Be 7
        }
    }

    It 'retries HTTP 503 with backoff then succeeds' {
        InModuleScope SnMetrics -Parameters @{ Cred = $script:TestCredential } {
            param($Cred)

            $global:SnTestIrmCall = 0
            $global:SnTestSleeps = [System.Collections.Generic.List[double]]::new()
            Mock Start-Sleep { param($Seconds) $global:SnTestSleeps.Add([double]$Seconds) }
            Mock Invoke-RestMethod {
                $global:SnTestIrmCall++
                if ($global:SnTestIrmCall -eq 1) {
                    $script:SnIrmTestStatusCode = 503
                    $script:SnIrmTestHeaders = @{}
                    return [pscustomobject]@{ error = 'unavailable' }
                }

                $script:SnIrmTestStatusCode = 200
                $script:SnIrmTestHeaders = @{}
                return [pscustomobject]@{ result = @([pscustomobject]@{ sys_id = 'after-503' }) }
            }

            $result = Invoke-SnRequest -Uri 'https://example.service-now.com/api/now/table/incident' `
                -Credential $Cred -TimeoutSec 30 -MaxRetries 5

            $result.StatusCode | Should -Be 200
            $result.Body.result[0].sys_id | Should -Be 'after-503'
            $global:SnTestIrmCall | Should -Be 2
            $global:SnTestSleeps.Count | Should -Be 1
            $global:SnTestSleeps[0] | Should -BeGreaterOrEqual 2
            $global:SnTestSleeps[0] | Should -BeLessThan 3
        }
    }

    It 'does not retry HTTP 401' {
        InModuleScope SnMetrics -Parameters @{ Cred = $script:TestCredential } {
            param($Cred)

            $global:SnTestIrmCall = 0
            Mock Start-Sleep { throw 'Start-Sleep should not be called for 401' }
            Mock Invoke-RestMethod {
                $global:SnTestIrmCall++
                $script:SnIrmTestStatusCode = 401
                $script:SnIrmTestHeaders = @{}
                return [pscustomobject]@{ error = [pscustomobject]@{ message = 'User Not Authenticated' } }
            }

            { Invoke-SnRequest -Uri 'https://example.service-now.com/api/now/table/incident' `
                    -Credential $Cred -TimeoutSec 30 -MaxRetries 5 } |
                Should -Throw -ExpectedMessage '*authentication/authorization failed*'

            $global:SnTestIrmCall | Should -Be 1
        }
    }

    It 'uses Cookie header for browser Session without Basic Authorization' {
        InModuleScope SnMetrics {
            $global:SnTestIrmHeaders = $null
            Mock Invoke-RestMethod {
                $global:SnTestIrmHeaders = $Headers
                $script:SnIrmTestStatusCode = 200
                $script:SnIrmTestHeaders = @{}
                return [pscustomobject]@{ result = @([pscustomobject]@{ sys_id = 'ok' }) }
            }

            $session = [pscustomobject]@{ CookieHeader = 'JSESSIONID=unit-test' }
            $result = Invoke-SnRequest -Uri 'https://example.service-now.com/api/now/table/incident' `
                -Session $session -TimeoutSec 30 -MaxRetries 0

            $result.StatusCode | Should -Be 200
            $global:SnTestIrmHeaders['Cookie'] | Should -Be 'JSESSIONID=unit-test'
            $global:SnTestIrmHeaders.ContainsKey('Authorization') | Should -BeFalse
        }
    }

    It 'sends X-UserToken with the browser cookie session' {
        InModuleScope SnMetrics {
            $global:SnTestIrmHeaders = $null
            Mock Invoke-RestMethod {
                $global:SnTestIrmHeaders = $Headers
                $script:SnIrmTestStatusCode = 200
                $script:SnIrmTestHeaders = @{}
                return [pscustomobject]@{ result = @([pscustomobject]@{ sys_id = 'ok' }) }
            }

            $session = [pscustomobject]@{
                CookieHeader = 'JSESSIONID=unit-test'
                UserToken    = 'unit-test-token'
            }
            $result = Invoke-SnRequest -Uri 'https://example.service-now.com/api/now/table/incident' `
                -Session $session -TimeoutSec 30 -MaxRetries 0

            $result.StatusCode | Should -Be 200
            $global:SnTestIrmHeaders['Cookie'] | Should -Be 'JSESSIONID=unit-test'
            $global:SnTestIrmHeaders['X-UserToken'] | Should -Be 'unit-test-token'
        }
    }
}
