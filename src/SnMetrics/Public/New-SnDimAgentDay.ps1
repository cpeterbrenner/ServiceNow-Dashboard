#Requires -Version 7.4
function New-SnDimAgentDay {
    <#
    .SYNOPSIS
        Builds DimAgentDay: roster agents × business days between start and end.

    .PARAMETER Roster
        roster.csv rows.

    .PARAMETER DimDate
        DimDate rows (IsBusinessDay = 1 rows are used).

    .PARAMETER Absences
        absences.csv rows (UserSysId, Date).

    .EXAMPLE
        New-SnDimAgentDay -Roster $config.Roster -DimDate $dimDate -Absences $config.Absences
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Roster,

        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$DimDate,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Absences = @()
    )

    $absenceSet = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )
    foreach ($a in @($Absences)) {
        $uid = [string]$a.UserSysId
        $d = [string]$a.Date
        if (-not [string]::IsNullOrWhiteSpace($uid) -and -not [string]::IsNullOrWhiteSpace($d)) {
            [void]$absenceSet.Add("$($uid.Trim())|$($d.Substring(0, [Math]::Min(10, $d.Length)))")
        }
    }

    $businessDays = @($DimDate | Where-Object { [int]$_.IsBusinessDay -eq 1 })
    $rows = [System.Collections.Generic.List[object]]::new()

    foreach ($agent in @($Roster)) {
        $key = [string]$agent.UserSysId
        if ([string]::IsNullOrWhiteSpace($key)) { continue }

        $start = $null
        $end = $null
        if (-not [string]::IsNullOrWhiteSpace([string]$agent.StartDate)) {
            $start = [datetime]::ParseExact(
                ([string]$agent.StartDate).Substring(0, 10),
                'yyyy-MM-dd',
                [System.Globalization.CultureInfo]::InvariantCulture
            ).Date
        }
        if (-not [string]::IsNullOrWhiteSpace([string]$agent.EndDate)) {
            $end = [datetime]::ParseExact(
                ([string]$agent.EndDate).Substring(0, 10),
                'yyyy-MM-dd',
                [System.Globalization.CultureInfo]::InvariantCulture
            ).Date
        }

        foreach ($d in $businessDays) {
            $date = [datetime]::ParseExact([string]$d.Date, 'yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
            if ($null -ne $start -and $date -lt $start) { continue }
            if ($null -ne $end -and $date -gt $end) { continue }

            $dateKey = [string]$d.Date
            $isAbsent = $absenceSet.Contains("$key|$dateKey")
            $rows.Add([pscustomobject]@{
                    AgentKey = $key
                    Date     = $dateKey
                    IsAbsent = [int]$isAbsent
                })
        }
    }

    return @($rows)
}
