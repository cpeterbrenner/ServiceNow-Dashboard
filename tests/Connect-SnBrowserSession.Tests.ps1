#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $modulePath = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
    Import-Module $modulePath -Force
}

Describe 'Test-SnBrowserSessionReady / cookie detection' {
    It 'rejects login.do URLs even when cookies exist' {
        InModuleScope SnMetrics {
            $cookies = @(
                [pscustomobject]@{ name = 'JSESSIONID'; value = 'abc' }
            )
            $ready = Test-SnBrowserSessionReady `
                -InstanceUrl 'https://example.service-now.com' `
                -PageUrl 'https://example.service-now.com/login.do' `
                -Cookies $cookies
            $ready | Should -BeFalse
        }
    }

    It 'rejects pages on a different host (SSO redirect)' {
        InModuleScope SnMetrics {
            $cookies = @(
                [pscustomobject]@{ name = 'JSESSIONID'; value = 'abc' }
            )
            $ready = Test-SnBrowserSessionReady `
                -InstanceUrl 'https://example.service-now.com' `
                -PageUrl 'https://login.microsoftonline.com/common/oauth2/v2.0/authorize' `
                -Cookies $cookies
            $ready | Should -BeFalse
        }
    }

    It 'accepts instance home URL with JSESSIONID cookie' {
        InModuleScope SnMetrics {
            $cookies = @(
                [pscustomobject]@{ name = 'JSESSIONID'; value = 'abc' }
                [pscustomobject]@{ name = 'glide_user_route'; value = 'x' }
            )
            $ready = Test-SnBrowserSessionReady `
                -InstanceUrl 'https://example.service-now.com' `
                -PageUrl 'https://example.service-now.com/now/nav/ui/classic/params/target/home.do' `
                -Cookies $cookies
            $ready | Should -BeTrue
        }
    }

    It 'rejects instance pages without session cookies' {
        InModuleScope SnMetrics {
            $cookies = @(
                [pscustomobject]@{ name = 'marketing_ok'; value = '1'; domain = 'example.service-now.com' }
            )
            $ready = Test-SnBrowserSessionReady `
                -InstanceUrl 'https://example.service-now.com' `
                -PageUrl 'https://example.service-now.com/navpage.do' `
                -Cookies $cookies
            $ready | Should -BeFalse
        }
    }

    It 'accepts via API probe when cookie names are nonstandard but Table API returns 200' {
        InModuleScope SnMetrics {
            Mock Test-SnBrowserApiWithCookies { $true }
            $cookies = @(
                [pscustomobject]@{ name = 'custom_sso'; value = 'x'; domain = '.service-now.com' }
            )
            $ready = Test-SnBrowserSessionReady `
                -InstanceUrl 'https://example.service-now.com' `
                -PageUrl 'https://example.service-now.com/navpage.do' `
                -Cookies $cookies `
                -AllowApiProbe
            $ready | Should -BeTrue
        }
    }

    It 'Format-SnCookieHeader builds name=value pairs without logging' {
        InModuleScope SnMetrics {
            $header = Format-SnCookieHeader -Cookies @(
                [pscustomobject]@{ name = 'JSESSIONID'; value = 'secret-value' }
                [pscustomobject]@{ name = 'glide_user_route'; value = 'route' }
            )
            $header | Should -Be 'JSESSIONID=secret-value; glide_user_route=route'
        }
    }
}

Describe 'Connect-SnBrowserSession wait/timeout (mocked)' {
    BeforeEach {
        Mock Write-SnLog { } -ModuleName SnMetrics
        Mock Write-Host { } -ModuleName SnMetrics
    }

    It 'returns a session when poll detects ready cookies' {
        InModuleScope SnMetrics {
            Mock Resolve-SnChromePath { 'C:\fake\chrome.exe' }
            Mock Get-SnFreeTcpPort { 19222 }
            Mock Start-Process {
                [pscustomobject]@{
                    Id        = 4242
                    HasExited = $false
                }
            }
            Mock Start-Sleep { }
            Mock Get-SnChromeDebugTargets {
                @(
                    [pscustomobject]@{
                        type                 = 'page'
                        url                  = 'https://example.service-now.com/navpage.do'
                        webSocketDebuggerUrl = 'ws://127.0.0.1:19222/devtools/page/1'
                    }
                )
            }
            Mock Get-SnChromeCookies {
                @(
                    [pscustomobject]@{ name = 'JSESSIONID'; value = 'mock-session'; domain = 'example.service-now.com' }
                    [pscustomobject]@{ name = 'glide_session_store'; value = 'store'; domain = 'example.service-now.com' }
                )
            }
            Mock Get-SnChromeUserToken { 'unit-test-token' }

            $settings = [pscustomobject]@{
                InstanceUrl             = 'https://example.service-now.com'
                BrowserLoginTimeoutSec  = 60
                BrowserLoginPollSeconds = 1
            }

            $session = Connect-SnBrowserSession -Settings $settings -InstanceUrl $settings.InstanceUrl `
                -TimeoutSec 60 -PollSeconds 1 -DebugPort 19222

            $session.CookieHeader | Should -Match 'JSESSIONID='
            $session.CookieNames | Should -Contain 'JSESSIONID'
            $session.UserToken | Should -Be 'unit-test-token'
            $session.OwnsChrome | Should -BeTrue
            $session.ChromeProcessId | Should -Be 4242
        }
    }

    It 'throws a clear timeout message when login never completes' {
        InModuleScope SnMetrics {
            Mock Resolve-SnChromePath { 'C:\fake\chrome.exe' }
            Mock Get-SnFreeTcpPort { 19223 }
            Mock Start-Process {
                [pscustomobject]@{
                    Id        = 4243
                    HasExited = $false
                }
            }
            Mock Start-Sleep { }
            Mock Get-SnChromeDebugTargets {
                @(
                    [pscustomobject]@{
                        type                 = 'page'
                        url                  = 'https://example.service-now.com/login.do'
                        webSocketDebuggerUrl = 'ws://127.0.0.1:19223/devtools/page/1'
                    }
                )
            }
            Mock Get-SnChromeCookies { @() }
            Mock Stop-SnChromeProcess { }
            Mock Remove-SnChromeProfileDirectory { }

            $settings = [pscustomobject]@{
                InstanceUrl             = 'https://example.service-now.com'
                BrowserLoginTimeoutSec  = 1
                BrowserLoginPollSeconds = 1
            }

            { Connect-SnBrowserSession -Settings $settings -InstanceUrl $settings.InstanceUrl `
                    -TimeoutSec 1 -PollSeconds 1 -DebugPort 19223 } |
                Should -Throw -ExpectedMessage '*Timed out after 1s waiting for an authenticated ServiceNow session*'
        }
    }

    It 'Disconnect-SnBrowserSession clears CookieHeader and removes temp profile' {
        InModuleScope SnMetrics {
            Mock Write-SnLog { }
            Mock Stop-SnChromeProcess { }
            $profile = Join-Path ([System.IO.Path]::GetTempPath()) ('SnMetrics-Test-' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $profile -Force | Out-Null
            $session = [pscustomobject]@{
                CookieHeader     = 'JSESSIONID=x'
                ChromeProcessId  = 999999
                ProfileDirectory = $profile
                OwnsChrome       = $true
            }
            Disconnect-SnBrowserSession -Session $session
            $session.CookieHeader | Should -BeNullOrEmpty
            (Test-Path -LiteralPath $profile) | Should -BeFalse
        }
    }

    It 'Get-SnChromeDebugTargets returns one object per Chrome target' {
        InModuleScope SnMetrics {
            Mock Invoke-WebRequest {
                [pscustomobject]@{
                    Content = @'
[
  {"type":"page","url":"https://example.service-now.com/sp","webSocketDebuggerUrl":"ws://127.0.0.1:9222/devtools/page/1"},
  {"type":"page","url":"https://www.google.com/search","webSocketDebuggerUrl":"ws://127.0.0.1:9222/devtools/page/2"}
]
'@
                }
            }

            $targets = @(Get-SnChromeDebugTargets -DebugPort 9222)
            $targets.Count | Should -Be 2
            $targets[0].type | Should -Be 'page'
            $targets[0].url | Should -Be 'https://example.service-now.com/sp'
            $page = Select-SnChromePageTarget -Targets $targets -InstanceUrl 'https://example.service-now.com'
            $page.url | Should -Be 'https://example.service-now.com/sp'
        }
    }

    It 'Get-SnChromeUserToken reads g_ck from the instance page' {
        InModuleScope SnMetrics {
            Mock Get-SnChromeDebugTargets {
                @(
                    [pscustomobject]@{
                        type                 = 'page'
                        url                  = 'https://example.service-now.com/sp'
                        webSocketDebuggerUrl = 'ws://127.0.0.1:9222/devtools/page/1'
                    }
                )
            }
            Mock Invoke-SnCdpCommand {
                param($Method)
                if ($Method -ne 'Runtime.evaluate') {
                    throw "unexpected CDP method $Method"
                }
                return [pscustomobject]@{
                    result = [pscustomobject]@{
                        type  = 'string'
                        value = 'unit-test-token'
                    }
                }
            }

            Get-SnChromeUserToken -DebugPort 9222 -InstanceUrl 'https://example.service-now.com' |
                Should -Be 'unit-test-token'
        }
    }

    It 'Get-SnChromeCookies reads cookies with Storage.getCookies' {
        InModuleScope SnMetrics {
            Mock Invoke-RestMethod {
                [pscustomobject]@{ webSocketDebuggerUrl = 'ws://127.0.0.1:9222/devtools/browser/test' }
            }
            Mock Invoke-SnCdpCommand {
                param($Method)
                $script:LastCdpMethod = $Method
                if ($Method -ne 'Storage.getCookies') {
                    throw "Chrome DevTools Protocol error for ${Method}: '$Method' wasn't found"
                }
                return [pscustomobject]@{
                    cookies = @(
                        [pscustomobject]@{ name = 'JSESSIONID'; value = 'mock-session'; domain = 'example.service-now.com' }
                    )
                }
            }

            $cookies = @(Get-SnChromeCookies -DebugPort 9222)
            $script:LastCdpMethod | Should -Be 'Storage.getCookies'
            $cookies.Count | Should -Be 1
            $cookies[0].name | Should -Be 'JSESSIONID'
        }
    }

    It 'Get-SnChromeCookies falls back to Network.getAllCookies when Storage.getCookies is missing' {
        InModuleScope SnMetrics {
            Mock Invoke-RestMethod {
                [pscustomobject]@{ webSocketDebuggerUrl = 'ws://127.0.0.1:9222/devtools/browser/test' }
            }
            Mock Invoke-SnCdpCommand {
                param($Method)
                if ($Method -eq 'Storage.getCookies') {
                    throw "Chrome DevTools Protocol error for Storage.getCookies: 'Storage.getCookies' wasn't found"
                }
                if ($Method -eq 'Network.getAllCookies') {
                    return [pscustomobject]@{
                        cookies = @(
                            [pscustomobject]@{ name = 'glide_user'; value = 'mock-user'; domain = 'example.service-now.com' }
                        )
                    }
                }
                throw "unexpected CDP method $Method"
            }

            $cookies = @(Get-SnChromeCookies -DebugPort 9222)
            $cookies.Count | Should -Be 1
            $cookies[0].name | Should -Be 'glide_user'
        }
    }

    It 'Disconnect-SnBrowserSession leaves a persistent profile when OwnsChrome is false' {
        InModuleScope SnMetrics {
            Mock Write-SnLog { }
            Mock Stop-SnChromeProcess { }
            $profile = Join-Path ([System.IO.Path]::GetTempPath()) ('SnMetrics-Persist-' + [guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $profile -Force | Out-Null
            try {
                $session = [pscustomobject]@{
                    CookieHeader     = 'JSESSIONID=x'
                    ChromeProcessId  = $null
                    ProfileDirectory = $profile
                    OwnsChrome       = $false
                }
                Disconnect-SnBrowserSession -Session $session
                $session.CookieHeader | Should -BeNullOrEmpty
                (Test-Path -LiteralPath $profile) | Should -BeTrue
            }
            finally {
                if (Test-Path -LiteralPath $profile) {
                    Remove-Item -LiteralPath $profile -Recurse -Force
                }
            }
        }
    }
}

Describe 'Invoke-SnRequest browser Cookie auth' {
    BeforeEach {
        Mock Write-SnLog { } -ModuleName SnMetrics
        Mock Start-Sleep { } -ModuleName SnMetrics
    }

    It 'sends Cookie header and omits Authorization when Session is provided' {
        InModuleScope SnMetrics {
            $global:SnTestIrmHeaders = $null
            Mock Invoke-RestMethod {
                $global:SnTestIrmHeaders = $Headers
                $script:SnIrmTestStatusCode = 200
                $script:SnIrmTestHeaders = @{}
                return [pscustomobject]@{ result = @() }
            }

            $session = [pscustomobject]@{
                CookieHeader = 'JSESSIONID=mock; glide_user_route=r'
            }

            $result = Invoke-SnRequest -Uri 'https://example.service-now.com/api/now/table/incident' `
                -Session $session -TimeoutSec 30 -MaxRetries 0

            $result.StatusCode | Should -Be 200
            $global:SnTestIrmHeaders['Cookie'] | Should -Be 'JSESSIONID=mock; glide_user_route=r'
            $global:SnTestIrmHeaders.ContainsKey('Authorization') | Should -BeFalse
        }
    }
}

Describe 'Resolve-SnAuth' {
    It 'prefers explicit Credential over Browser AuthMode' {
        InModuleScope SnMetrics {
            $cred = [pscredential]::new(
                'test.user',
                (ConvertTo-SecureString 'x' -AsPlainText -Force)
            )
            $settings = [pscustomobject]@{
                AuthMode         = 'Browser'
                CredentialTarget = 'unused'
            }
            $auth = Resolve-SnAuth -Settings $settings -Credential $cred
            $auth.AuthMode | Should -Be 'Basic'
            $auth.OwnsSession | Should -BeFalse
            $auth.Credential.UserName | Should -Be 'test.user'
            $auth.Session | Should -BeNullOrEmpty
        }
    }

    It 'prefers explicit Session' {
        InModuleScope SnMetrics {
            $session = [pscustomobject]@{ CookieHeader = 'JSESSIONID=a' }
            $settings = [pscustomobject]@{ AuthMode = 'Basic' }
            $auth = Resolve-SnAuth -Settings $settings -Session $session
            $auth.AuthMode | Should -Be 'Browser'
            $auth.Session.CookieHeader | Should -Be 'JSESSIONID=a'
            $auth.OwnsSession | Should -BeFalse
        }
    }
}
