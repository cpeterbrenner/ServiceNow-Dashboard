#Requires -Version 7.4
function New-SnDimAgent {
    <#
    .SYNOPSIS
        Builds DimAgent rows from the roster (optionally enriched by sys_user CSV).

    .PARAMETER Roster
        roster.csv rows.

    .PARAMETER SysUsers
        Optional sys_user rows with sys_id, name, user_name.

    .PARAMETER AsOfDate
        Date used for IsActive (yyyy-MM-dd or DateTime). Default today Eastern.

    .PARAMETER Settings
        Settings for TimeZoneId when AsOfDate is omitted.

    .EXAMPLE
        New-SnDimAgent -Roster $config.Roster -Settings $config.Settings
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Roster,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$SysUsers = @(),

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$AsOfDate,

        [Parameter(Mandatory)]
        [pscustomobject]$Settings
    )

    $tzId = [string]$Settings.TimeZoneId
    if ($null -eq $AsOfDate) {
        $AsOfDate = (ConvertTo-SnEasternDateTime -UtcDateTime ([datetime]::UtcNow) -TimeZoneId $tzId).Date
    }
    else {
        $AsOfDate = ([datetime]$AsOfDate).Date
    }

    $userById = @{}
    foreach ($u in @($SysUsers)) {
        $id = Get-SnRowProperty -Row $u -Name 'sys_id'
        if (-not [string]::IsNullOrWhiteSpace($id)) {
            $userById[$id] = $u
        }
    }

    $rows = foreach ($agent in @($Roster)) {
        $key = [string]$agent.UserSysId
        $name = [string]$agent.AgentName
        $userName = [string]$agent.UserName
        if ($userById.ContainsKey($key)) {
            $u = $userById[$key]
            $n = Get-SnRowProperty -Row $u -Name 'name'
            $un = Get-SnRowProperty -Row $u -Name 'user_name'
            if (-not [string]::IsNullOrWhiteSpace($n)) { $name = $n }
            if (-not [string]::IsNullOrWhiteSpace($un)) { $userName = $un }
        }

        $start = $null
        $end = $null
        if (-not [string]::IsNullOrWhiteSpace([string]$agent.StartDate)) {
            $start = [datetime]::ParseExact(
                ([string]$agent.StartDate).Substring(0, [Math]::Min(10, ([string]$agent.StartDate).Length)),
                'yyyy-MM-dd',
                [System.Globalization.CultureInfo]::InvariantCulture
            )
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$agent.EndDate)) {
            $end = [datetime]::ParseExact(
                ([string]$agent.EndDate).Substring(0, [Math]::Min(10, ([string]$agent.EndDate).Length)),
                'yyyy-MM-dd',
                [System.Globalization.CultureInfo]::InvariantCulture
            )
        }

        $isActive = $true
        if ($null -ne $start -and $AsOfDate -lt $start.Date) { $isActive = $false }
        if ($null -ne $end -and $AsOfDate -gt $end.Date) { $isActive = $false }

        [pscustomobject]@{
            AgentKey  = $key
            AgentName = $name
            UserName  = $userName
            StartDate = if ($null -eq $start) { $null } else { Format-SnIsoDate -Value $start }
            EndDate   = if ($null -eq $end) { $null } else { Format-SnIsoDate -Value $end }
            IsActive  = [int]$isActive
        }
    }

    return @($rows)
}
