#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force
}

Describe 'Get-SnOpenTicketRowBackColor' {
    It 'keeps the normal row background when an Open ticket is younger than 5 business days' {
        Get-SnOpenTicketRowBackColor -State 'Open' -BusinessDaysOpen 4 | Should -Be '#FFFFFF'
    }

    It 'uses #FFF472 when an Open ticket is exactly 5 business days old' {
        Get-SnOpenTicketRowBackColor -State 'Open' -BusinessDaysOpen 5 | Should -Be '#FFF472'
    }

    It 'uses #FFF472 when an Open ticket is 9 business days old' {
        Get-SnOpenTicketRowBackColor -State 'Open' -BusinessDaysOpen 9 | Should -Be '#FFF472'
    }

    It 'uses #FF715B when an Open ticket is exactly 10 business days old' {
        Get-SnOpenTicketRowBackColor -State 'Open' -BusinessDaysOpen 10 | Should -Be '#FF715B'
    }

    It 'uses #FF715B when an Open ticket is older than 10 business days' {
        Get-SnOpenTicketRowBackColor -State 'Open' -BusinessDaysOpen 11 | Should -Be '#FF715B'
    }

    It 'keeps the normal row background for Assigned, Work in progress, and Waiting for response' {
        Get-SnOpenTicketRowBackColor -State 'Assigned' -BusinessDaysOpen 12 | Should -Be '#FFFFFF'
        Get-SnOpenTicketRowBackColor -State 'Work in progress' -BusinessDaysOpen 12 | Should -Be '#FFFFFF'
        Get-SnOpenTicketRowBackColor -State 'Waiting for response' -BusinessDaysOpen 12 | Should -Be '#FFFFFF'
    }

    It 'requires State to be exactly Open' {
        Get-SnOpenTicketRowBackColor -State 'open' -BusinessDaysOpen 12 | Should -Be '#FFFFFF'
        Get-SnOpenTicketRowBackColor -State 'Open ' -BusinessDaysOpen 12 | Should -Be '#FFFFFF'
    }

    It 'keeps the normal row background when age is blank' {
        Get-SnOpenTicketRowBackColor -State 'Open' -BusinessDaysOpen $null | Should -Be '#FFFFFF'
        Get-SnOpenTicketRowBackColor -State 'Open' -BusinessDaysOpen '' | Should -Be '#FFFFFF'
    }
}
