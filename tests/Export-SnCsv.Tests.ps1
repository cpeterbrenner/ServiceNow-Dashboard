#Requires -Version 7.4
Describe 'Export-SnCsv' {
    BeforeAll {
        $script:TempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("SnMetrics-ExportCsv-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:TempRoot -Force | Out-Null
        Import-Module (Join-Path $PSScriptRoot '..\src\SnMetrics\SnMetrics.psd1') -Force
    }

    AfterAll {
        if (Test-Path -LiteralPath $script:TempRoot) {
            Remove-Item -LiteralPath $script:TempRoot -Recurse -Force
        }
    }

    It 'writes an empty file when input is empty and ColumnNames is omitted' {
        $path = Join-Path $script:TempRoot 'empty.csv'
        Export-SnCsv -InputObject @() -Path $path
        (Get-Item -LiteralPath $path).Length | Should -Be 0
    }

    It 'writes a header-only CSV when input is empty and ColumnNames is supplied' {
        $path = Join-Path $script:TempRoot 'header-only.csv'
        Export-SnCsv -InputObject @() -Path $path -ColumnNames @('TicketKey', 'TicketNumber')
        $text = [System.IO.File]::ReadAllText($path)
        $text.Trim() | Should -Be '"TicketKey","TicketNumber"'
        @(Import-Csv -LiteralPath $path).Count | Should -Be 0
    }

    It 'writes rows with a header when input is non-empty' {
        $path = Join-Path $script:TempRoot 'rows.csv'
        $rows = @(
            [pscustomobject]@{ TicketKey = 'a'; TicketNumber = 'INC1' }
        )
        Export-SnCsv -InputObject $rows -Path $path
        $imported = @(Import-Csv -LiteralPath $path)
        $imported.Count | Should -Be 1
        $imported[0].TicketNumber | Should -Be 'INC1'
    }
}
