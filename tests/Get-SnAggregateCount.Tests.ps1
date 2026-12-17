#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force

    $script:TestCredential = [pscredential]::new(
        'test.user',
        (ConvertTo-SecureString 'not-a-real-password' -AsPlainText -Force)
    )
    $script:TestSettings = [pscustomobject]@{
        InstanceUrl       = 'https://example.service-now.com'
        RequestTimeoutSec = 30
        MaxRetries        = 2
    }
}

Describe 'Get-SnAggregateCount' {
    BeforeEach {
        Mock Write-SnLog { } -ModuleName SnMetrics
    }

    It 'parses result.stats.count from the Aggregate API response' {
        Mock Invoke-SnRequest -ModuleName SnMetrics -MockWith {
            [pscustomobject]@{
                Body       = [pscustomobject]@{
                    result = [pscustomobject]@{
                        stats = [pscustomobject]@{ count = '42' }
                    }
                }
                Headers    = @{}
                StatusCode = 200
            }
        }

        $count = Get-SnAggregateCount -Table incident -Query 'active=true' `
            -Settings $script:TestSettings -Credential $script:TestCredential
        $count | Should -Be 42

        Should -Invoke Invoke-SnRequest -ModuleName SnMetrics -Times 1 -ParameterFilter {
            $Uri -match '/api/now/stats/incident\?' -and
            $Uri -match 'sysparm_count=true' -and
            $Uri -match 'sysparm_query='
        }
    }

    It 'throws when the Aggregate response has no count' {
        Mock Invoke-SnRequest -ModuleName SnMetrics -MockWith {
            [pscustomobject]@{
                Body       = [pscustomobject]@{ result = [pscustomobject]@{} }
                Headers    = @{}
                StatusCode = 200
            }
        }

        { Get-SnAggregateCount -Table incident -Query '' `
                -Settings $script:TestSettings -Credential $script:TestCredential } |
            Should -Throw -ExpectedMessage '*no count*'
    }
}
