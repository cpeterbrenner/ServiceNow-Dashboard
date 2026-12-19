#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Get-SnAssigneeDisplayName' {
    It 'prefers assigned_to.name over a sys_id' {
        $row = [pscustomobject]@{
            assigned_to        = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
            'assigned_to.name' = 'Pat Outside'
        }
        Get-SnAssigneeDisplayName -Row $row | Should -Be 'Pat Outside'
    }

    It 'uses list.do assigned_to display name when .name is missing' {
        $row = [pscustomobject]@{ assigned_to = 'Pat Outside' }
        Get-SnAssigneeDisplayName -Row $row | Should -Be 'Pat Outside'
    }

    It 'returns a name that is not on the roster' {
        $row = [pscustomobject]@{
            assigned_to        = 'Pat Outside'
            'assigned_to.name' = 'Pat Outside'
        }
        Get-SnAssigneeDisplayName -Row $row | Should -Be 'Pat Outside'
    }

    It 'looks up a sys_id in SysIdToName when no display name is present' {
        $row = [pscustomobject]@{ assigned_to = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' }
        $map = @{ 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' = 'Example Agent One' }
        Get-SnAssigneeDisplayName -Row $row -SysIdToName $map | Should -Be 'Example Agent One'
    }

    It 'returns null when only a sys_id is available and no lookup matches' {
        $row = [pscustomobject]@{ assigned_to = 'cccccccccccccccccccccccccccccccc' }
        Get-SnAssigneeDisplayName -Row $row | Should -BeNullOrEmpty
    }

    It 'strips an inactive suffix' {
        $row = [pscustomobject]@{ 'assigned_to.name' = 'Pat Outside (inactive)' }
        Get-SnAssigneeDisplayName -Row $row | Should -Be 'Pat Outside'
    }

    It 'returns null for a blank assignee' {
        $row = [pscustomobject]@{ assigned_to = ''; 'assigned_to.name' = '' }
        Get-SnAssigneeDisplayName -Row $row | Should -BeNullOrEmpty
    }
}
