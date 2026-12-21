#Requires -Version 7.4
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    $script:repoRoot = Split-Path -Parent $PSScriptRoot
    $repoRoot = $script:repoRoot
    Import-Module (Join-Path $repoRoot 'src' 'SnMetrics' 'SnMetrics.psd1') -Force

    function New-TransformConfig {
        param(
            [Parameter(Mandatory)]
            [string]$Root
        )

        $configRoot = Join-Path $Root 'config'
        New-Item -ItemType Directory -Path $configRoot | Out-Null
        Copy-Item -Path (Join-Path $repoRoot 'config' '*') -Destination $configRoot -Recurse
        $settingsPath = Join-Path $configRoot 'settings.json'
        $settings = Get-Content -LiteralPath $settingsPath -Raw -Encoding utf8 | ConvertFrom-Json
        $settings.InstanceUrl = 'https://example.service-now.com'
        $utf8NoBom = New-Object System.Text.UTF8Encoding $false
        [System.IO.File]::WriteAllText($settingsPath, ($settings | ConvertTo-Json -Depth 6), $utf8NoBom)
        return $configRoot
    }

    function New-TransformFixture {
        $root = Join-Path ([IO.Path]::GetTempPath()) ("SnTransform-" + [guid]::NewGuid().ToString('N'))
        $raw = Join-Path $root 'raw'
        $curated = Join-Path $root 'curated'
        $docs = Join-Path $root 'docs'
        New-Item -ItemType Directory -Path $raw | Out-Null
        New-Item -ItemType Directory -Path $curated | Out-Null
        New-Item -ItemType Directory -Path $docs | Out-Null

        $offering = 'AAES North America User IT Workplace'
        $agent1 = '00000000000000000000000000000001'
        $agent2 = '00000000000000000000000000000002'
        $incidents = [System.Collections.Generic.List[object]]::new()
        $n = 0

        foreach ($priority in 1..5) {
            for ($i = 1; $i -le 5; $i++) {
                $n++
                $day = 1 + (($n - 1) % 20)
                $opened = '2026-06-{0:D2} 13:00:00' -f $day          # UTC ~ 09:00 ET
                $comment = '2026-06-{0:D2} 13:10:00' -f $day
                $resolved = '2026-06-{0:D2} 13:25:00' -f $day
                $updated = $resolved
                $sysId = 'inc{0:D4}' -f $n
                $incidents.Add([pscustomobject]@{
                        sys_id                  = $sysId
                        number                  = ('INC{0:D7}' -f $n)
                        opened_at               = $opened
                        opened_by               = $agent1
                        'opened_by.name'        = 'Example Agent One'
                        caller_id               = 'caller1'
                        'caller_id.user_name'   = 'jcaller'
                        company                 = 'co1'
                        'company.name'          = 'Acme Corp'
                        'service_offering.name' = $offering
                        priority                = [string]$priority
                        state                   = '6'
                        contact_type            = 'phone'
                        short_description       = 'VPN drops'
                        category                = 'Network'
                        subcategory             = 'VPN'
                        assigned_to             = $agent1
                        'assigned_to.name'      = 'Example Agent One'
                        'assignment_group.name' = 'HD'
                        resolved_at             = $resolved
                        resolved_by             = $agent1
                        'resolved_by.name'      = 'Example Agent One'
                        closed_at               = $resolved
                        reopen_count            = '0'
                        reassignment_count      = '0'
                        hold_reason             = ''
                        active                  = 'false'
                        sys_updated_on          = $updated
                        _comment_at             = $comment
                    })
            }
        }

        # Out-of-scope rows to exercise defensive drops
        $incidents.Add([pscustomobject]@{
                sys_id = 'bsi1'; number = 'INC9999991'; opened_at = '2026-06-01 13:00:00'
                opened_by = $agent1; 'opened_by.name' = 'A'; caller_id = 'c'; 'caller_id.user_name' = 'c'
                company = 'bsi'; 'company.name' = 'BSI Test'; 'service_offering.name' = $offering
                priority = '3'; state = '6'; contact_type = 'phone'; category = 'x'; subcategory = 'y'
                assigned_to = $agent1; 'assigned_to.name' = 'A'; 'assignment_group.name' = 'HD'
                resolved_at = '2026-06-01 14:00:00'; resolved_by = $agent1; 'resolved_by.name' = 'A'
                closed_at = ''; reopen_count = '0'; reassignment_count = '0'; hold_reason = ''
                active = 'false'; sys_updated_on = '2026-06-01 14:00:00'; _comment_at = ''
            })
        $incidents.Add([pscustomobject]@{
                sys_id = 'off1'; number = 'INC9999992'; opened_at = '2026-06-01 13:00:00'
                opened_by = $agent1; 'opened_by.name' = 'A'; caller_id = 'c'; 'caller_id.user_name' = 'c'
                company = 'co'; 'company.name' = 'Acme'; 'service_offering.name' = 'Wrong Offering'
                priority = '3'; state = '6'; contact_type = 'phone'; category = 'x'; subcategory = 'y'
                assigned_to = $agent1; 'assigned_to.name' = 'A'; 'assignment_group.name' = 'HD'
                resolved_at = '2026-06-01 14:00:00'; resolved_by = $agent1; 'resolved_by.name' = 'A'
                closed_at = ''; reopen_count = '0'; reassignment_count = '0'; hold_reason = ''
                active = 'false'; sys_updated_on = '2026-06-01 14:00:00'; _comment_at = ''
            })

        $journals = @(
            foreach ($inc in $incidents) {
                if ([string]::IsNullOrWhiteSpace([string]$inc._comment_at)) { continue }
                [pscustomobject]@{
                    sys_id         = 'j-' + $inc.sys_id
                    element_id     = $inc.sys_id
                    name           = 'incident'
                    element        = 'comments'
                    sys_created_on = $inc._comment_at
                    sys_created_by = 'eagent1'
                }
            }
        )

        $cleanIncidents = foreach ($inc in $incidents) {
            $copy = $inc | Select-Object * -ExcludeProperty _comment_at
            $copy
        }

        $reqItems = @(
            [pscustomobject]@{
                sys_id = 'ritm1'; number = 'RITM0000001'; opened_at = '2026-06-02 13:00:00'
                opened_by = $agent2; 'opened_by.name' = 'Example Agent Two'
                requested_for = 'u1'; 'requested_for.user_name' = 'user1'
                company = 'co1'; 'company.name' = 'Acme Corp'
                'service_offering.name' = $offering
                priority = '2'; state = '3'; contact_type = 'email'
                short_description = 'Laptop request'
                'cat_item.name' = 'Laptop'
                assigned_to = $agent2; 'assigned_to.name' = 'Example Agent Two'
                closed_at = '2026-06-02 15:00:00'; closed_by = 'not-on-roster'; 'closed_by.name' = 'Other'
                reassignment_count = '0'; active = 'false'; sys_updated_on = '2026-06-02 15:00:00'
            }
        )

        $tasks = @(
            [pscustomobject]@{
                sys_id = 'task1'; number = 'SCTASK1'; request_item = 'ritm1'
                assigned_to = $agent2; opened_at = '2026-06-02 13:30:00'
                closed_at = '2026-06-02 14:45:00'; closed_by = $agent2
                state = '3'; reassignment_count = '0'; sys_updated_on = '2026-06-02 14:45:00'
            }
        )

        Export-SnCsv -InputObject $cleanIncidents -Path (Join-Path $raw 'incident.csv')
        Export-SnCsv -InputObject $reqItems -Path (Join-Path $raw 'sc_req_item.csv')
        Export-SnCsv -InputObject $tasks -Path (Join-Path $raw 'sc_task.csv')
        Export-SnCsv -InputObject $journals -Path (Join-Path $raw 'journal_comments.csv')
        Export-SnCsv -InputObject @() -Path (Join-Path $raw 'state_changes.csv')

        [pscustomobject]@{
            Root     = $root
            Raw      = $raw
            Curated  = $curated
            Docs     = $docs
        }
    }
}

Describe 'Invoke-SnTransform' {
    BeforeEach {
        Mock Write-SnLog { } -ModuleName SnMetrics
        $script:Fx = New-TransformFixture
        $script:Fx | Add-Member -NotePropertyName Config -NotePropertyValue (New-TransformConfig -Root $script:Fx.Root) -Force
    }

    AfterEach {
        if ($script:Fx -and (Test-Path -LiteralPath $script:Fx.Root)) {
            Remove-Item -LiteralPath $script:Fx.Root -Recurse -Force
        }
    }

    It 'writes curated tables, OpenedBusinessDayIndex, validation sample, and UTF-8 no BOM' {
        $asOf = [datetime]::Parse('2026-06-20T17:00:00Z').ToUniversalTime()
        $result = Invoke-SnTransform -ConfigRoot $script:Fx.Config -DataRoot $script:Fx.Root -DocsPath $script:Fx.Docs -AsOfUtc $asOf

        $result.Status | Should -Be 'Success'
        $result.FactTicketCount | Should -Be 26  # 25 incidents + 1 request (2 dropped)
        $result.DroppedBsi | Should -Be 1
        $result.DroppedOffering | Should -Be 1

        $factPath = Join-Path $script:Fx.Curated 'FactTicket.csv'
        $dimDatePath = Join-Path $script:Fx.Curated 'DimDate.csv'
        $dimAgentPath = Join-Path $script:Fx.Curated 'DimAgent.csv'
        $dimAgentDayPath = Join-Path $script:Fx.Curated 'DimAgentDay.csv'
        $dimTargetPath = Join-Path $script:Fx.Curated 'DimTarget.csv'
        $scorePath = Join-Path $script:Fx.Curated 'ConfigScore.csv'
        $samplePath = Join-Path $script:Fx.Docs 'validation-sample.csv'

        foreach ($p in @($factPath, $dimDatePath, $dimAgentPath, $dimAgentDayPath, $dimTargetPath, $scorePath, $samplePath)) {
            Test-Path -LiteralPath $p | Should -BeTrue
            $bytes = [IO.File]::ReadAllBytes($p)
            if ($bytes.Length -ge 3) {
                -not ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) | Should -BeTrue
            }
        }

        $facts = @(Import-Csv -LiteralPath $factPath)
        $facts.Count | Should -Be 26
        @($facts | Where-Object { $_.IsResolved -eq '1' -and [string]::IsNullOrWhiteSpace($_.ResolveMin) }).Count |
            Should -Be 0
        @($facts | Where-Object { [string]::IsNullOrWhiteSpace($_.OpenedBusinessDayIndex) }).Count |
            Should -Be 0
        foreach ($fact in $facts) {
            $fact.TicketUrl | Should -Be (Get-SnTicketUrl -InstanceUrl 'https://example.service-now.com' -TicketType $fact.TicketType -TicketKey $fact.TicketKey)
        }
        @($facts | Where-Object { $_.TicketType -eq 'Incident' -and $_.ShortDescription -ne 'VPN drops' }).Count |
            Should -Be 0
        @($facts | Where-Object { $_.TicketType -eq 'Request' }).ShortDescription |
            Should -Be 'Laptop request'
        @($facts | Where-Object { $_.TicketType -eq 'Request' }).ResolvedByKey |
            Should -Be '00000000000000000000000000000002'

        $sample = @(Import-Csv -LiteralPath $samplePath)
        $sample.Count | Should -Be 25
        foreach ($priority in 1..5) {
            @($sample | Where-Object { [int]$_.Priority -eq $priority }).Count |
                Should -BeGreaterOrEqual 3
        }

        @(Import-Csv -LiteralPath $dimTargetPath).Count | Should -Be 10
        @(Import-Csv -LiteralPath $scorePath).Count | Should -Be 8
        @(Import-Csv -LiteralPath $dimAgentPath).Count | Should -BeGreaterOrEqual 2

        $facts[0].PSObject.Properties.Name | Should -Contain 'CallerName'
        $facts[0].PSObject.Properties.Name | Should -Contain 'IsVip'
        $facts[0].PSObject.Properties.Name | Should -Contain 'AssignedToName'
        @($facts | Where-Object { $_.IsVip -eq '1' }).Count | Should -Be 0
        @($facts | Where-Object { $_.AssignedToName -match '^[0-9a-fA-F]{32}$' }).Count | Should -Be 0
        ($facts | Where-Object { $_.TicketType -eq 'Incident' } | Select-Object -First 1).AssignedToName |
            Should -Be 'Example Agent One'
    }

    It 'flags tickets whose caller display name is on the VIP list' {
        $configRoot = Join-Path ([IO.Path]::GetTempPath()) ("SnVipCfg-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $configRoot | Out-Null
        Copy-Item -Path (Join-Path $repoRoot 'config' '*') -Destination $configRoot -Recurse
        $utf8NoBom = New-Object System.Text.UTF8Encoding $false
        $settingsPath = Join-Path $configRoot 'settings.json'
        $settings = Get-Content -LiteralPath $settingsPath -Raw -Encoding utf8 | ConvertFrom-Json
        $settings.InstanceUrl = 'https://example.service-now.com'
        [System.IO.File]::WriteAllText($settingsPath, ($settings | ConvertTo-Json -Depth 6), $utf8NoBom)
        [System.IO.File]::WriteAllText((Join-Path $configRoot 'vip.csv'), "VipName`nJane VIP`n", $utf8NoBom)

        $incPath = Join-Path $script:Fx.Raw 'incident.csv'
        $incidents = @(Import-Csv -LiteralPath $incPath)
        $incidents += [pscustomobject]@{
            sys_id                  = 'vipinc1'
            number                  = 'INC8880001'
            opened_at               = '2026-06-10 13:00:00'
            opened_by               = '00000000000000000000000000000001'
            'opened_by.name'        = 'Example Agent One'
            caller_id               = 'Jane VIP'
            'caller_id.name'        = 'Jane VIP'
            'caller_id.user_name'   = 'jvip'
            company                 = 'co1'
            'company.name'          = 'Acme Corp'
            'service_offering.name' = 'AAES North America User IT Workplace'
            priority                = '3'
            state                   = '2'
            contact_type            = 'phone'
            category                = 'Network'
            subcategory             = 'VPN'
            assigned_to             = '00000000000000000000000000000001'
            'assigned_to.name'      = 'Example Agent One'
            'assignment_group.name' = 'HD'
            resolved_at             = ''
            resolved_by             = ''
            'resolved_by.name'      = ''
            closed_at               = ''
            reopen_count            = '0'
            reassignment_count      = '0'
            hold_reason             = ''
            active                  = 'true'
            sys_updated_on          = '2026-06-10 13:00:00'
        }
        Export-SnCsv -InputObject $incidents -Path $incPath

        try {
            $asOf = [datetime]::Parse('2026-06-20T17:00:00Z').ToUniversalTime()
            $result = Invoke-SnTransform -ConfigRoot $configRoot -DataRoot $script:Fx.Root `
                -DocsPath $script:Fx.Docs -AsOfUtc $asOf
            $result.Status | Should -Be 'Success'

            $facts = @(Import-Csv -LiteralPath (Join-Path $script:Fx.Curated 'FactTicket.csv'))
            $vip = @($facts | Where-Object { $_.TicketNumber -eq 'INC8880001' })
            $vip.Count | Should -Be 1
            $vip[0].CallerName | Should -Be 'Jane VIP'
            $vip[0].AssignedToName | Should -Be 'Example Agent One'
            $vip[0].IsVip | Should -Be '1'
            $vip[0].IsOpen | Should -Be '1'
            @($facts | Where-Object { $_.TicketNumber -ne 'INC8880001' -and $_.IsVip -eq '1' }).Count |
                Should -Be 0
        }
        finally {
            Remove-Item -LiteralPath $configRoot -Recurse -Force
        }
    }

    It 'writes AssignedToName for assignees who are not on the roster' {
        $incPath = Join-Path $script:Fx.Raw 'incident.csv'
        $incidents = @(Import-Csv -LiteralPath $incPath)
        $incidents += [pscustomobject]@{
            sys_id                  = 'outinc1'
            number                  = 'INC7770001'
            opened_at               = '2026-06-11 13:00:00'
            opened_by               = '00000000000000000000000000000001'
            'opened_by.name'        = 'Example Agent One'
            caller_id               = 'caller1'
            'caller_id.name'        = 'Pat Caller'
            'caller_id.user_name'   = 'jcaller'
            company                 = 'co1'
            'company.name'          = 'Acme Corp'
            'service_offering.name' = 'AAES North America User IT Workplace'
            priority                = '3'
            state                   = '2'
            contact_type            = 'phone'
            category                = 'Network'
            subcategory             = 'VPN'
            assigned_to             = 'Pat Outside'
            'assigned_to.name'      = 'Pat Outside'
            'assignment_group.name' = 'HD'
            resolved_at             = ''
            resolved_by             = ''
            'resolved_by.name'      = ''
            closed_at               = ''
            reopen_count            = '0'
            reassignment_count      = '0'
            hold_reason             = ''
            active                  = 'true'
            sys_updated_on          = '2026-06-11 13:00:00'
        }
        Export-SnCsv -InputObject $incidents -Path $incPath

        $asOf = [datetime]::Parse('2026-06-20T17:00:00Z').ToUniversalTime()
        $result = Invoke-SnTransform -ConfigRoot $script:Fx.Config -DataRoot $script:Fx.Root -DocsPath $script:Fx.Docs -AsOfUtc $asOf
        $result.Status | Should -Be 'Success'

        $facts = @(Import-Csv -LiteralPath (Join-Path $script:Fx.Curated 'FactTicket.csv'))
        $outside = @($facts | Where-Object { $_.TicketNumber -eq 'INC7770001' })
        $outside.Count | Should -Be 1
        $outside[0].AssignedToName | Should -Be 'Pat Outside'
        $outside[0].AssignedToKey | Should -Be 'Pat Outside'
    }
}

Describe 'New-SnDimDate' {
    It 'covers 13 months back to 1 month ahead with BusinessDayIndex' {
        $settings = [pscustomobject]@{ TimeZoneId = 'Eastern Standard Time' }
        $asOf = [datetime]::Parse('2026-06-15T12:00:00Z').ToUniversalTime()
        $rows = @(New-SnDimDate -Holidays @([pscustomobject]@{ Date = '2026-07-03'; Name = 'X' }) `
                -Settings $settings -AsOfUtc $asOf)

        $rows.Count | Should -BeGreaterThan 400
        $first = $rows[0]
        $last = $rows[-1]
        $first.Date | Should -Be '2025-05-15'
        $last.Date | Should -Be '2026-07-15'
        ($rows | Where-Object { $_.Date -eq '2026-07-03' }).IsHoliday | Should -Be '1'
        ($rows | Where-Object { $_.Date -eq '2026-07-03' }).IsBusinessDay | Should -Be '0'
        [int]($rows | Where-Object { $_.Date -eq '2026-07-02' }).BusinessDayIndex |
            Should -BeLessThan ([int]($rows | Where-Object { $_.Date -eq '2026-07-06' }).BusinessDayIndex)
    }
}
