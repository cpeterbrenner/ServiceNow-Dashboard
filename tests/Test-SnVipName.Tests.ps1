#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Test-SnVipName' {
    It 'matches a VIP name case-insensitively' {
        $vips = @([pscustomobject]@{ VipName = 'Jane Doe' })
        Test-SnVipName -CallerName '  jane doe ' -VipUsers $vips | Should -BeTrue
    }

    It 'returns false for a non-VIP caller and a blank name' {
        $vips = @([pscustomobject]@{ VipName = 'Jane Doe' })
        Test-SnVipName -CallerName 'Other Person' -VipUsers $vips | Should -BeFalse
        Test-SnVipName -CallerName '' -VipUsers $vips | Should -BeFalse
        Test-SnVipName -CallerName $null -VipUsers $vips | Should -BeFalse
    }

    It 'returns false when the VIP list is empty' {
        Test-SnVipName -CallerName 'Jane Doe' -VipUsers @() | Should -BeFalse
        Test-SnVipName -CallerName 'Jane Doe' -VipUsers $null | Should -BeFalse
    }
}
