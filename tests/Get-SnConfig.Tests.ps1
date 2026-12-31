#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    $modulePath = Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1'
    Import-Module $modulePath -Force

    function New-TempConfigRoot {
        $source = Join-Path $repoRoot 'config'
        $tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("SnConfig-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $tempRoot | Out-Null
        Copy-Item -Path (Join-Path $source '*') -Destination $tempRoot -Recurse
        $tempRoot
    }

    function Write-Utf8NoBom {
        param(
            [Parameter(Mandatory)]
            [string]$Path,
            [Parameter(Mandatory)]
            [string]$Content
        )
        $utf8NoBom = New-Object System.Text.UTF8Encoding $false
        [System.IO.File]::WriteAllText($Path, $Content, $utf8NoBom)
    }
}

Describe 'Get-SnConfig' {
    It 'loads and returns all config sections from the project config folder' {
        $config = Get-SnConfig -ConfigRoot (Join-Path $repoRoot 'config')

        $config.Settings.ServiceOfferingName | Should -Be 'AAES North America User IT Workplace'
        $config.Settings.OpenedByExcludeName | Should -Be 'Guest Guest'
        $config.Settings.OpenedByExcludeKeepShortDescription | Should -Be 'BSP New Hire Equipment Request'
        $contains = @($config.Settings.CompanyExcludeContains)
        $contains | Should -Contain 'M.C.F. Equipment'
        $contains | Should -Contain 'Lenworth Building Services'
        $contains | Should -Contain 'Nex Industries Supplies'
        $contains | Should -Contain 'Dock & Door Holding'
        $contains | Should -Contain 'Mar-Lin Distributing'
        $contains | Should -Contain 'SDA Sales US'
        $contains | Should -Contain 'J. H. Enterprises'
        $contains | Should -Contain 'Pro-Door & Dock Systems'
        $contains | Should -Contain 'Door Doctor Ottawa'
        $contains | Should -Contain 'Door Doctor'
        $contains.Count | Should -Be 10
        $config.Settings.FirstResponseSourceOrder.Count | Should -Be 3
        $config.Targets.Count | Should -Be 10
        $config.Holidays.Count | Should -BeGreaterThan 0
        $config.Roster.Count | Should -Be 2
        $config.Absences.Count | Should -Be 0
        $config.Channels.Count | Should -Be 6
        $config.VipUsers.Count | Should -Be 0
        $config.ScoreConfig.Count | Should -Be 8

        $weightSum = ($config.ScoreConfig | Measure-Object -Property Weight -Sum).Sum
        $weightSum | Should -Be 100
    }

    It 'throws when a required settings.json key is missing' {
        $temp = New-TempConfigRoot
        try {
            $settings = Get-Content -LiteralPath (Join-Path $temp 'settings.json') -Raw | ConvertFrom-Json
            $settings.PSObject.Properties.Remove('PageSize')
            Write-Utf8NoBom -Path (Join-Path $temp 'settings.json') -Content ($settings | ConvertTo-Json -Depth 5)

            { Get-SnConfig -ConfigRoot $temp } | Should -Throw -ExpectedMessage '*settings.json*PageSize*'
        }
        finally {
            Remove-Item -LiteralPath $temp -Recurse -Force
        }
    }

    It 'throws when score_config.csv weights do not sum to 100' {
        $temp = New-TempConfigRoot
        try {
            $rows = @(Import-Csv -LiteralPath (Join-Path $temp 'score_config.csv'))
            $rows[0].Weight = '15'
            $rows | Export-Csv -LiteralPath (Join-Path $temp 'score_config.csv') -Encoding utf8

            { Get-SnConfig -ConfigRoot $temp } | Should -Throw -ExpectedMessage '*score_config.csv*sum to 100*'
        }
        finally {
            Remove-Item -LiteralPath $temp -Recurse -Force
        }
    }

    It 'throws when targets.csv is missing a required priority for a ticket type' {
        $temp = New-TempConfigRoot
        try {
            $rows = @(Import-Csv -LiteralPath (Join-Path $temp 'targets.csv') |
                Where-Object { -not ($_.TicketType -eq 'Incident' -and $_.Priority -eq '3') })
            $rows | Export-Csv -LiteralPath (Join-Path $temp 'targets.csv') -Encoding utf8

            { Get-SnConfig -ConfigRoot $temp } | Should -Throw -ExpectedMessage '*targets.csv*Incident*Priority=3*'
        }
        finally {
            Remove-Item -LiteralPath $temp -Recurse -Force
        }
    }

    It 'throws when roster.csv has EndDate before StartDate' {
        $temp = New-TempConfigRoot
        try {
            $content = @'
AgentName,UserSysId,UserName,StartDate,EndDate
Bad Agent,00000000000000000000000000000099,badagent,2026-06-01,2026-01-01
'@
            Write-Utf8NoBom -Path (Join-Path $temp 'roster.csv') -Content $content

            { Get-SnConfig -ConfigRoot $temp } | Should -Throw -ExpectedMessage '*roster.csv row 2*EndDate*before StartDate*'
        }
        finally {
            Remove-Item -LiteralPath $temp -Recurse -Force
        }
    }

    It 'throws when vip.csv is missing' {
        $temp = New-TempConfigRoot
        try {
            Remove-Item -LiteralPath (Join-Path $temp 'vip.csv') -Force
            { Get-SnConfig -ConfigRoot $temp } | Should -Throw -ExpectedMessage '*vip.csv*'
        }
        finally {
            Remove-Item -LiteralPath $temp -Recurse -Force
        }
    }

    It 'throws when vip.csv has a blank VipName' {
        $temp = New-TempConfigRoot
        try {
            Write-Utf8NoBom -Path (Join-Path $temp 'vip.csv') -Content "VipName,Extra`n,placeholder`n"
            { Get-SnConfig -ConfigRoot $temp } | Should -Throw -ExpectedMessage '*vip.csv row 2*VipName is required*'
        }
        finally {
            Remove-Item -LiteralPath $temp -Recurse -Force
        }
    }

    It 'throws when vip.csv has a duplicate VipName' {
        $temp = New-TempConfigRoot
        try {
            $content = @'
VipName
Jane Doe
jane doe
'@
            Write-Utf8NoBom -Path (Join-Path $temp 'vip.csv') -Content $content
            { Get-SnConfig -ConfigRoot $temp } | Should -Throw -ExpectedMessage '*vip.csv row 3*duplicate VipName*'
        }
        finally {
            Remove-Item -LiteralPath $temp -Recurse -Force
        }
    }

    It 'throws when holidays.csv has a duplicate Date' {
        $temp = New-TempConfigRoot
        try {
            $content = @'
Date,Name
2026-01-01,New Year's Day
2026-01-01,Duplicate holiday
'@
            Write-Utf8NoBom -Path (Join-Path $temp 'holidays.csv') -Content $content

            { Get-SnConfig -ConfigRoot $temp } | Should -Throw -ExpectedMessage '*holidays.csv row 3*duplicate Date*'
        }
        finally {
            Remove-Item -LiteralPath $temp -Recurse -Force
        }
    }
}
