#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Get-SnOpenTicketRowFontColor' {
    It 'keeps the normal font color when an Open ticket is younger than 5 business days' {
        Get-SnOpenTicketRowFontColor -State 'Open' -BusinessDaysOpen 4 | Should -Be '#0B1D47'
    }

    It 'uses #FF715B when an Open ticket is exactly 5 business days old' {
        Get-SnOpenTicketRowFontColor -State 'Open' -BusinessDaysOpen 5 | Should -Be '#FF715B'
    }

    It 'uses #FF715B when an Open ticket is 9 business days old' {
        Get-SnOpenTicketRowFontColor -State 'Open' -BusinessDaysOpen 9 | Should -Be '#FF715B'
    }

    It 'uses #B55041 when an Open ticket is exactly 10 business days old' {
        Get-SnOpenTicketRowFontColor -State 'Open' -BusinessDaysOpen 10 | Should -Be '#B55041'
    }

    It 'uses #B55041 when an Open ticket is older than 10 business days' {
        Get-SnOpenTicketRowFontColor -State 'Open' -BusinessDaysOpen 11 | Should -Be '#B55041'
    }

    It 'keeps the normal font color for Assigned, Work in progress, and Waiting for response' {
        Get-SnOpenTicketRowFontColor -State 'Assigned' -BusinessDaysOpen 12 | Should -Be '#0B1D47'
        Get-SnOpenTicketRowFontColor -State 'Work in progress' -BusinessDaysOpen 12 | Should -Be '#0B1D47'
        Get-SnOpenTicketRowFontColor -State 'Waiting for response' -BusinessDaysOpen 12 | Should -Be '#0B1D47'
    }

    It 'requires State to be exactly Open' {
        Get-SnOpenTicketRowFontColor -State 'open' -BusinessDaysOpen 12 | Should -Be '#0B1D47'
        Get-SnOpenTicketRowFontColor -State 'Open ' -BusinessDaysOpen 12 | Should -Be '#0B1D47'
    }

    It 'keeps the normal font color when age is blank' {
        Get-SnOpenTicketRowFontColor -State 'Open' -BusinessDaysOpen $null | Should -Be '#0B1D47'
        Get-SnOpenTicketRowFontColor -State 'Open' -BusinessDaysOpen '' | Should -Be '#0B1D47'
    }
}
