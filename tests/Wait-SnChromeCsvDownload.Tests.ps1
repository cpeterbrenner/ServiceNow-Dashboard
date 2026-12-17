#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $modulePath = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
    Import-Module $modulePath -Force
}

Describe 'Wait-SnChromeCsvDownload' {
    BeforeEach {
        $script:TempDownloads = Join-Path ([System.IO.Path]::GetTempPath()) ("SnDl-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:TempDownloads | Out-Null
    }

    AfterEach {
        if ($script:TempDownloads -and (Test-Path -LiteralPath $script:TempDownloads)) {
            Remove-Item -LiteralPath $script:TempDownloads -Recurse -Force
        }
    }

    It 'returns the new stable CSV and ignores pre-existing files' {
        $old = Join-Path $script:TempDownloads 'old.csv'
        Set-Content -LiteralPath $old -Value 'a,b' -Encoding utf8

        $newPath = Join-Path $script:TempDownloads 'incident.csv'
        $start = Get-Date
        Set-Content -LiteralPath $newPath -Value 'sys_id,number' -Encoding utf8

        $calls = [pscustomobject]@{ Sleep = 0; Child = 0 }
        $getChild = {
            param($Path, $Filter)
            $calls.Child++
            Get-ChildItem -Path $Path -Filter $Filter -File -ErrorAction SilentlyContinue
        }.GetNewClosure()

        $getItem = {
            param($Path)
            Get-Item -LiteralPath $Path
        }

        $sleep = {
            param($Seconds)
            $calls.Sleep++
        }.GetNewClosure()

        $before = @{ $old = $true }
        $result = Wait-SnChromeCsvDownload `
            -DownloadsFolder $script:TempDownloads `
            -BeforePaths $before `
            -StartTime $start.AddSeconds(-1) `
            -TimeoutSec 30 `
            -PollSeconds 1 `
            -GetChildItemCommand $getChild `
            -GetItemCommand $getItem `
            -SleepCommand $sleep

        $result.FullName | Should -Be $newPath
        $calls.Sleep | Should -BeGreaterThan 0
    }

    It 'throws when no new CSV appears before timeout' {
        $getChild = {
            param($Path, $Filter)
            @()
        }
        $sleep = { param($Seconds) }

        { Wait-SnChromeCsvDownload `
                -DownloadsFolder $script:TempDownloads `
                -BeforePaths @{} `
                -StartTime (Get-Date).AddSeconds(-30) `
                -TimeoutSec 1 `
                -PollSeconds 1 `
                -GetChildItemCommand $getChild `
                -GetItemCommand { param($Path) Get-Item -LiteralPath $Path } `
                -SleepCommand $sleep } |
            Should -Throw -ExpectedMessage '*No new CSV*'
    }

    It 'skips while a .crdownload is present then accepts the finished file' {
        $start = (Get-Date).AddSeconds(-5)
        $csvPath = Join-Path $script:TempDownloads 'ritm.csv'
        Set-Content -LiteralPath $csvPath -Value 'sys_id' -Encoding utf8

        $state = [pscustomobject]@{ Pass = 0 }
        $getChild = {
            param($Path, $Filter)
            $state.Pass++
            if ($Filter -eq '*.crdownload' -and $state.Pass -le 2) {
                return @(
                    [pscustomobject]@{
                        FullName      = (Join-Path $Path 'ritm.csv.crdownload')
                        Name          = 'ritm.csv.crdownload'
                        Length        = 10
                        LastWriteTime = Get-Date
                    }
                )
            }
            if ($Filter -eq '*.csv') {
                return @(Get-ChildItem -Path $Path -Filter $Filter -File -ErrorAction SilentlyContinue)
            }
            return @()
        }.GetNewClosure()

        $result = Wait-SnChromeCsvDownload `
            -DownloadsFolder $script:TempDownloads `
            -BeforePaths @{} `
            -StartTime $start `
            -TimeoutSec 30 `
            -PollSeconds 1 `
            -GetChildItemCommand $getChild `
            -GetItemCommand { param($Path) Get-Item -LiteralPath $Path } `
            -SleepCommand { param($Seconds) }

        $result.Name | Should -Be 'ritm.csv'
    }
}

Describe 'ConvertFrom-SnListDoCsv' {
    BeforeEach {
        $script:TempCsv = Join-Path ([System.IO.Path]::GetTempPath()) ("SnCsv-" + [guid]::NewGuid().ToString('N') + '.csv')
    }

    AfterEach {
        if ($script:TempCsv -and (Test-Path -LiteralPath $script:TempCsv)) {
            Remove-Item -LiteralPath $script:TempCsv -Force
        }
    }

    It 'keeps rows when headers already match field names' {
        @(
            'sys_id,number'
            'abc,INC001'
        ) | Set-Content -LiteralPath $script:TempCsv -Encoding utf8

        $rows = @(ConvertFrom-SnListDoCsv -Path $script:TempCsv -Fields 'sys_id,number')
        $rows.Count | Should -Be 1
        $rows[0].sys_id | Should -Be 'abc'
        $rows[0].number | Should -Be 'INC001'
    }

    It 'maps label headers to field names by position' {
        @(
            '"Sys ID","Number"'
            '"xyz","INC002"'
        ) | Set-Content -LiteralPath $script:TempCsv -Encoding utf8

        $rows = @(ConvertFrom-SnListDoCsv -Path $script:TempCsv -Fields 'sys_id,number')
        $rows.Count | Should -Be 1
        $rows[0].sys_id | Should -Be 'xyz'
        $rows[0].number | Should -Be 'INC002'
    }

    It 'accepts a single field name under StrictMode' {
        @(
            'sys_id'
            'abc123'
            'def456'
        ) | Set-Content -LiteralPath $script:TempCsv -Encoding utf8

        Set-StrictMode -Version Latest
        $rows = @(ConvertFrom-SnListDoCsv -Path $script:TempCsv -Fields 'sys_id')
        $rows.Count | Should -Be 2
        $rows[0].sys_id | Should -Be 'abc123'
        $rows[1].sys_id | Should -Be 'def456'
    }
}
