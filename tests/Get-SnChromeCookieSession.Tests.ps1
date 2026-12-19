#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Get-SnChromeCookieSession' {
    BeforeEach {
        Mock Write-SnLog { } -ModuleName SnMetrics
        Mock Write-Host { } -ModuleName SnMetrics
        Mock Start-Sleep { } -ModuleName SnMetrics
        Mock Get-SnChromeDebugTargets {
            @([pscustomobject]@{
                    type                 = 'page'
                    url                  = 'https://example.service-now.com/now/nav/ui/home'
                    webSocketDebuggerUrl = 'ws://127.0.0.1/devtools/page/1'
                })
        } -ModuleName SnMetrics
        Mock Get-SnChromeCookies {
            @(
                [pscustomobject]@{ name = 'JSESSIONID'; value = 'session-value'; domain = 'example.service-now.com' }
                [pscustomobject]@{ name = 'glide_user'; value = 'user-value'; domain = 'example.service-now.com' }
            )
        } -ModuleName SnMetrics
        Mock Test-SnBrowserSessionReady { $true } -ModuleName SnMetrics
        Mock Get-SnChromeUserToken { 'unit-test-token' } -ModuleName SnMetrics
    }

    It 'returns a cookie session without owning Chrome' {
        $session = Get-SnChromeCookieSession -InstanceUrl 'https://example.service-now.com' `
            -DebugPort 9222 -ProfileDirectory 'C:\SnMetrics\ChromeProfile' -TimeoutSec 5 -PollSeconds 1

        $session.InstanceUrl | Should -Be 'https://example.service-now.com'
        $session.OwnsChrome | Should -BeFalse
        $session.DebugPort | Should -Be 9222
        $session.CookieNames | Should -Contain 'JSESSIONID'
        $session.CookieHeader | Should -Match 'JSESSIONID='
        $session.UserToken | Should -Be 'unit-test-token'
    }

    It 'throws a close-Chrome message when remote debugging never answers' {
        Mock Get-SnChromeDebugTargets { throw 'connection refused' } -ModuleName SnMetrics

        { Get-SnChromeCookieSession -InstanceUrl 'https://example.service-now.com' `
                -DebugPort 9222 -TimeoutSec 1 -PollSeconds 1 } |
            Should -Throw -ExpectedMessage '*remote debugging was not reachable*'
    }
}
