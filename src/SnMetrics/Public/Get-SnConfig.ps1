#Requires -Version 7.4
function Get-SnConfig {
    <#
    .SYNOPSIS
        Loads and validates all SnMetrics configuration files.

    .DESCRIPTION
        Reads settings.json plus targets, holidays, roster, absences, channels,
        vip, and score_config CSV files from a config folder. Validates required settings
        keys, score weights summing to 100, targets covering priorities 1–5 for Incident
        and Request, roster date ranges, unique holiday dates, and unique VIP names.
        Throws errors that name the file and row when validation fails.

    .PARAMETER ConfigRoot
        Path to the folder containing settings.json and the config CSV files.
        Defaults to <repo>/config relative to the module location.

    .EXAMPLE
        Get-SnConfig

        Loads configuration from the project's config folder.

    .EXAMPLE
        Get-SnConfig -ConfigRoot ./config

        Loads configuration from an explicit folder path.

    .OUTPUTS
        PSCustomObject with Settings, Targets, Holidays, Roster, Absences, Channels,
        VipUsers, and ScoreConfig properties.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$ConfigRoot
    )

    if (-not $PSBoundParameters.ContainsKey('ConfigRoot') -or [string]::IsNullOrWhiteSpace($ConfigRoot)) {
        $ConfigRoot = Join-Path $script:SnMetricsRepoRoot 'config'
    }

    $ConfigRoot = (Resolve-Path -LiteralPath $ConfigRoot).Path

    $settingsPath     = Join-Path $ConfigRoot 'settings.json'
    $targetsPath      = Join-Path $ConfigRoot 'targets.csv'
    $holidaysPath     = Join-Path $ConfigRoot 'holidays.csv'
    $rosterPath       = Join-Path $ConfigRoot 'roster.csv'
    $absencesPath     = Join-Path $ConfigRoot 'absences.csv'
    $channelsPath     = Join-Path $ConfigRoot 'channels.csv'
    $vipPath          = Join-Path $ConfigRoot 'vip.csv'
    $scoreConfigPath  = Join-Path $ConfigRoot 'score_config.csv'

    foreach ($requiredPath in @(
            $settingsPath, $targetsPath, $holidaysPath, $rosterPath,
            $absencesPath, $channelsPath, $vipPath, $scoreConfigPath
        )) {
        if (-not (Test-Path -LiteralPath $requiredPath)) {
            throw "Config file not found: $requiredPath"
        }
    }

    $settings = Get-Content -LiteralPath $settingsPath -Raw -Encoding utf8 | ConvertFrom-Json
    $requiredKeys = @(
        'InstanceUrl', 'ServiceOfferingName', 'CompanyExcludePrefix', 'CompanyExcludeContains', 'OpenedByExcludeName', 'OpenedByExcludeKeepShortDescription', 'HistoryMonths',
        'PageSize', 'IncrementalOverlapMinutes', 'MaxRetries', 'RequestTimeoutSec',
        'CredentialTarget', 'DataRoot', 'FcrWindowBusinessMinutes', 'AgedBacklogBusinessDays',
        'OnHoldStaleBusinessDays', 'BusinessDayStart', 'BusinessDayEnd', 'TimeZoneId',
        'FirstResponseSourceOrder', 'AuthMode', 'BrowserLoginTimeoutSec', 'BrowserLoginPollSeconds',
        'CsvDownloadTimeoutSec'
    )
    $missingKeys = @()
    foreach ($key in $requiredKeys) {
        if ($null -eq $settings.PSObject.Properties[$key]) {
            $missingKeys += $key
        }
    }
    if ($missingKeys.Count -gt 0) {
        $keyList = $missingKeys -join ', '
        throw "settings.json is missing required key(s): $keyList"
    }

    $authMode = [string]$settings.AuthMode
    if ($authMode -notin @('Browser', 'Basic')) {
        throw "settings.json AuthMode must be 'Browser' or 'Basic' (got '$authMode')."
    }
    if ([int]$settings.BrowserLoginTimeoutSec -lt 1) {
        throw 'settings.json BrowserLoginTimeoutSec must be at least 1.'
    }
    if ([int]$settings.BrowserLoginPollSeconds -lt 1) {
        throw 'settings.json BrowserLoginPollSeconds must be at least 1.'
    }
    if ([int]$settings.CsvDownloadTimeoutSec -lt 1) {
        throw 'settings.json CsvDownloadTimeoutSec must be at least 1.'
    }
    if ([string]::IsNullOrWhiteSpace([string]$settings.OpenedByExcludeName)) {
        throw 'settings.json OpenedByExcludeName must be a non-empty display name.'
    }
    if ([string]::IsNullOrWhiteSpace([string]$settings.OpenedByExcludeKeepShortDescription)) {
        throw 'settings.json OpenedByExcludeKeepShortDescription must be a non-empty short description.'
    }
    $companyExcludeContains = @(Get-SnCompanyExcludeContains -Settings $settings)
    if ($companyExcludeContains.Count -eq 0) {
        throw 'settings.json CompanyExcludeContains must list at least one company-name phrase.'
    }
    foreach ($phrase in $companyExcludeContains) {
        if ($phrase -match '[%\^]') {
            throw "settings.json CompanyExcludeContains value '$phrase' contains characters that are not safe in a LIKE clause."
        }
    }

    $targets = @(Import-Csv -LiteralPath $targetsPath -Encoding utf8)
    Test-SnTargetsConfig -Targets $targets -FileName 'targets.csv'

    $holidays = @(Import-Csv -LiteralPath $holidaysPath -Encoding utf8)
    Test-SnHolidaysConfig -Holidays $holidays -FileName 'holidays.csv'

    $roster = @(Import-Csv -LiteralPath $rosterPath -Encoding utf8)
    Test-SnRosterConfig -Roster $roster -FileName 'roster.csv'

    $absences = @(Import-Csv -LiteralPath $absencesPath -Encoding utf8)
    $channels = @(Import-Csv -LiteralPath $channelsPath -Encoding utf8)
    $vipUsers = @(Import-Csv -LiteralPath $vipPath -Encoding utf8)
    Test-SnVipConfig -VipUsers $vipUsers -FileName 'vip.csv'

    $scoreConfig = @(Import-Csv -LiteralPath $scoreConfigPath -Encoding utf8)
    Test-SnScoreConfig -ScoreConfig $scoreConfig -FileName 'score_config.csv'

    [pscustomobject]@{
        ConfigRoot  = $ConfigRoot
        Settings    = $settings
        Targets     = $targets
        Holidays    = $holidays
        Roster      = $roster
        Absences    = $absences
        Channels    = $channels
        VipUsers    = $vipUsers
        ScoreConfig = $scoreConfig
    }
}
