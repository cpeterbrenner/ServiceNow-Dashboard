#Requires -Version 7.4
function Test-FactTicketDataQuality {
    <#
    .SYNOPSIS
        Runs FactTicket data-quality checks for reconciliation.

    .DESCRIPTION
        FAIL checks: duplicate TicketKey; resolved with null/blank ResolveMin;
        negative ResolveMin; Priority outside 1–5; CompanyName starting with
        CompanyExcludePrefix or containing a CompanyExcludeContains phrase.
        INFO (count only): resolved tickets whose ResolvedByKey is non-empty
        and not on the roster.

    .PARAMETER FactTickets
        FactTicket rows (from Import-SnCsv).

    .PARAMETER CompanyExcludePrefix
        Prefix from settings (for example BSI).

    .PARAMETER CompanyExcludeContains
        Company-name phrases from settings (for example M.C.F. Equipment).

    .PARAMETER RosterAgentKeys
        AgentKey / UserSysId values from DimAgent or roster.

    .EXAMPLE
        Test-FactTicketDataQuality -FactTickets $rows -CompanyExcludePrefix 'BSI' -CompanyExcludeContains @('M.C.F. Equipment') -RosterAgentKeys $keys
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$FactTickets = @(),

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$CompanyExcludePrefix,

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [string[]]$CompanyExcludeContains = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [string[]]$RosterAgentKeys = @()
    )

    $rows = @($FactTickets | Where-Object { $null -ne $_ })
    $roster = [System.Collections.Generic.HashSet[string]]::new(
        [StringComparer]::OrdinalIgnoreCase
    )
    foreach ($key in @($RosterAgentKeys)) {
        if (-not [string]::IsNullOrWhiteSpace($key)) {
            [void]$roster.Add($key.Trim())
        }
    }

    $results = [System.Collections.Generic.List[object]]::new()

    $addResult = {
        param(
            [string]$CheckName,
            [int]$Count,
            [string]$Severity,
            [string]$Message
        )
        $status = if ($Count -gt 0 -and $Severity -eq 'FAIL') {
            'FAIL'
        }
        elseif ($Count -gt 0 -and $Severity -eq 'INFO') {
            'INFO'
        }
        else {
            'PASS'
        }
        $results.Add([pscustomobject]@{
                CheckType  = 'DataQuality'
                CheckName  = $CheckName
                MonthKey   = ''
                Table      = 'FactTicket'
                TicketType = ''
                ApiCount   = $null
                FactCount  = $Count
                DiffAbs    = $null
                DiffPct    = $null
                Status     = $status
                Message    = $Message
            })
    }

    $keys = @($rows | ForEach-Object { [string]$_.TicketKey })
    $dupCount = 0
    if ($keys.Count -gt 0) {
        $extra = @(
            $keys |
                Group-Object |
                Where-Object { $_.Count -gt 1 } |
                ForEach-Object { $_.Count - 1 }
        )
        if ($extra.Count -gt 0) {
            $dupCount = [int]($extra | Measure-Object -Sum).Sum
        }
    }
    & $addResult 'DuplicateTicketKey' $dupCount 'FAIL' 'Extra rows sharing a TicketKey (beyond the first).'

    $resolvedNullMin = 0
    foreach ($row in $rows) {
        if ([string]$row.IsResolved -eq '1' -and [string]::IsNullOrWhiteSpace([string]$row.ResolveMin)) {
            $resolvedNullMin++
        }
    }
    & $addResult 'ResolvedNullResolveMin' $resolvedNullMin 'FAIL' 'Resolved tickets with blank ResolveMin.'

    $negativeMin = 0
    foreach ($row in $rows) {
        $text = [string]$row.ResolveMin
        if ([string]::IsNullOrWhiteSpace($text)) { continue }
        $n = 0.0
        if ([double]::TryParse($text, [System.Globalization.NumberStyles]::Float,
                [System.Globalization.CultureInfo]::InvariantCulture, [ref]$n) -and $n -lt 0) {
            $negativeMin++
        }
    }
    & $addResult 'NegativeResolveMin' $negativeMin 'FAIL' 'Tickets with ResolveMin less than zero.'

    $badPriority = 0
    foreach ($row in $rows) {
        $p = 0
        if (-not [int]::TryParse([string]$row.Priority, [ref]$p) -or $p -lt 1 -or $p -gt 5) {
            $badPriority++
        }
    }
    & $addResult 'PriorityOutOfRange' $badPriority 'FAIL' 'Tickets with Priority outside 1–5.'

    $companySettings = [pscustomobject]@{
        CompanyExcludePrefix   = $CompanyExcludePrefix
        CompanyExcludeContains = @($CompanyExcludeContains)
    }
    $excludedCompanyRows = 0
    foreach ($row in $rows) {
        if (Test-SnCompanyExcluded -CompanyName ([string]$row.CompanyName) -Settings $companySettings) {
            $excludedCompanyRows++
        }
    }
    & $addResult 'CompanyExcludePrefix' $excludedCompanyRows 'FAIL' 'Tickets whose CompanyName matches a company exclusion rule.'

    $nonRoster = 0
    foreach ($row in $rows) {
        if ([string]$row.IsResolved -ne '1') { continue }
        $resolver = ([string]$row.ResolvedByKey).Trim()
        if ([string]::IsNullOrWhiteSpace($resolver)) { continue }
        if (-not $roster.Contains($resolver)) {
            $nonRoster++
        }
    }
    & $addResult 'ResolverNotOnRoster' $nonRoster 'INFO' 'Resolved tickets whose ResolvedByKey is not on the roster (informational).'

    return $results.ToArray()
}
