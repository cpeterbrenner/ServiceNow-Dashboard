#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

Describe 'Register-DailyTask.ps1 runtime' {
    It 'throws a clear error on non-Windows hosts' {
        $scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts' 'Register-DailyTask.ps1'
        if (-not ($IsLinux -or $IsMacOS)) {
            Set-ItResult -Skipped -Because 'This guard is only exercised on non-Windows agents'
            return
        }

        { & $scriptPath } | Should -Throw -ExpectedMessage '*Windows Task Scheduler*'
    }
}
