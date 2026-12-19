#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $modulePath = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
    Import-Module $modulePath -Force
}

Describe 'Request-SnChromeLogin' {
    BeforeEach {
        $script:TempProfile = Join-Path ([System.IO.Path]::GetTempPath()) ("SnChromeProf-" + [guid]::NewGuid().ToString('N'))
        Mock Write-SnLog { } -ModuleName SnMetrics
        Mock Resolve-SnChromePath { 'C:\fake\chrome.exe' } -ModuleName SnMetrics
    }

    AfterEach {
        if ($script:TempProfile -and (Test-Path -LiteralPath $script:TempProfile)) {
            Remove-Item -LiteralPath $script:TempProfile -Recurse -Force
        }
    }

    It 'returns a single object with ProfileDirectory even when Read-Host emits a string' {
        # Reproduces the live StrictMode failure: Read-Host output must not pollute
        # the pipeline or $login.ProfileDirectory throws "property cannot be found".
        Set-StrictMode -Version Latest
        $login = Request-SnChromeLogin `
            -InstanceUrl 'https://example.service-now.com' `
            -ProfileDirectory $script:TempProfile `
            -StartProcessCommand { param($FilePath, $ArgumentList) } `
            -ReadHostCommand { param($Prompt) 'user-pressed-enter' }

        ($login -is [System.Array]) | Should -BeFalse
        { $null = $login.ProfileDirectory } | Should -Not -Throw
        $login.ProfileDirectory | Should -Be $script:TempProfile
        $login.InstanceUrl | Should -Be 'https://example.service-now.com'
        $login.PortalUrl | Should -Be 'https://example.service-now.com/sp'
        $login.DebugPort | Should -BeGreaterThan 1023
    }

    It 'starts Chrome with a remote debugging port' {
        $script:StartedArgs = $null
        $login = Request-SnChromeLogin `
            -InstanceUrl 'https://example.service-now.com' `
            -ProfileDirectory $script:TempProfile `
            -StartProcessCommand {
                param($FilePath, $ArgumentList)
                $script:StartedArgs = @($ArgumentList)
            } `
            -ReadHostCommand { param($Prompt) 'user-pressed-enter' }

        ($script:StartedArgs -join ' ') | Should -Match '--remote-debugging-port=\d+'
        $script:StartedArgs | Should -Contain "--remote-debugging-port=$($login.DebugPort)"
    }

    It 'Get-SnChromeLoginProfileDirectory tolerates array pollution under StrictMode' {
        InModuleScope SnMetrics {
            Set-StrictMode -Version Latest
            $polluted = @(
                'user-pressed-enter'
                [pscustomobject]@{ ProfileDirectory = 'C:\SnMetrics\ChromeProfile' }
            )
            $dir = Get-SnChromeLoginProfileDirectory -Login $polluted
            $dir | Should -Be 'C:\SnMetrics\ChromeProfile'
        }
    }

    It 'Get-SnChromeLoginProfileDirectory falls back when Login is null' {
        InModuleScope SnMetrics {
            $expected = Join-Path $env:LOCALAPPDATA 'SnMetrics\ChromeProfile'
            Get-SnChromeLoginProfileDirectory -Login $null | Should -Be $expected
        }
    }
}
