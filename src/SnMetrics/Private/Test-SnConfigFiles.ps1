#Requires -Version 7.4

function Test-SnTargetsConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Targets,

        [Parameter(Mandatory)]
        [string]$FileName
    )

    $requiredTypes = @('Incident', 'Request')
    $requiredPriorities = 1..5

    for ($i = 0; $i -lt $Targets.Count; $i++) {
        $row = $Targets[$i]
        $rowNumber = $i + 2
        if ([string]::IsNullOrWhiteSpace($row.TicketType) -or [string]::IsNullOrWhiteSpace($row.Priority)) {
            throw "$FileName row ${rowNumber}: TicketType and Priority are required."
        }
        $priority = 0
        if (-not [int]::TryParse([string]$row.Priority, [ref]$priority)) {
            throw "$FileName row ${rowNumber}: Priority must be an integer; got '$($row.Priority)'."
        }
    }

    foreach ($ticketType in $requiredTypes) {
        foreach ($priority in $requiredPriorities) {
            $match = $Targets | Where-Object {
                $_.TicketType -eq $ticketType -and [int]$_.Priority -eq $priority
            }
            if (-not $match) {
                throw "${FileName}: missing target for TicketType='$ticketType' Priority=$priority (priorities 1-5 required for Incident and Request)."
            }
        }
    }
}

function Test-SnHolidaysConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Holidays,

        [Parameter(Mandatory)]
        [string]$FileName
    )

    $seen = @{}
    for ($i = 0; $i -lt $Holidays.Count; $i++) {
        $row = $Holidays[$i]
        $rowNumber = $i + 2
        $dateText = [string]$row.Date
        if ([string]::IsNullOrWhiteSpace($dateText)) {
            throw "$FileName row ${rowNumber}: Date is required."
        }

        $parsed = [datetime]::MinValue
        if (-not [datetime]::TryParseExact(
                $dateText,
                'yyyy-MM-dd',
                [System.Globalization.CultureInfo]::InvariantCulture,
                [System.Globalization.DateTimeStyles]::None,
                [ref]$parsed
            )) {
            throw "$FileName row ${rowNumber}: Date must be yyyy-MM-dd; got '$dateText'."
        }

        if ($seen.ContainsKey($dateText)) {
            $firstRow = $seen[$dateText]
            throw "$FileName row ${rowNumber}: duplicate Date '$dateText' (also on row $firstRow). Holiday dates must be unique."
        }
        $seen[$dateText] = $rowNumber
    }
}

function Test-SnRosterConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Roster,

        [Parameter(Mandatory)]
        [string]$FileName
    )

    for ($i = 0; $i -lt $Roster.Count; $i++) {
        $row = $Roster[$i]
        $rowNumber = $i + 2

        if ([string]::IsNullOrWhiteSpace($row.AgentName) -or
            [string]::IsNullOrWhiteSpace($row.UserSysId) -or
            [string]::IsNullOrWhiteSpace($row.UserName) -or
            [string]::IsNullOrWhiteSpace($row.StartDate)) {
            throw "$FileName row ${rowNumber}: AgentName, UserSysId, UserName, and StartDate are required."
        }

        $startDate = [datetime]::MinValue
        if (-not [datetime]::TryParseExact(
                [string]$row.StartDate,
                'yyyy-MM-dd',
                [System.Globalization.CultureInfo]::InvariantCulture,
                [System.Globalization.DateTimeStyles]::None,
                [ref]$startDate
            )) {
            throw "$FileName row ${rowNumber}: StartDate must be yyyy-MM-dd; got '$($row.StartDate)'."
        }

        $endText = [string]$row.EndDate
        if (-not [string]::IsNullOrWhiteSpace($endText)) {
            $endDate = [datetime]::MinValue
            if (-not [datetime]::TryParseExact(
                    $endText,
                    'yyyy-MM-dd',
                    [System.Globalization.CultureInfo]::InvariantCulture,
                    [System.Globalization.DateTimeStyles]::None,
                    [ref]$endDate
                )) {
                throw "$FileName row ${rowNumber}: EndDate must be yyyy-MM-dd or empty; got '$endText'."
            }
            if ($endDate -lt $startDate) {
                throw "$FileName row ${rowNumber}: EndDate '$endText' is before StartDate '$($row.StartDate)'."
            }
        }
    }
}

function Test-SnVipConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$VipUsers,

        [Parameter(Mandatory)]
        [string]$FileName
    )

    $seen = @{}
    for ($i = 0; $i -lt $VipUsers.Count; $i++) {
        $row = $VipUsers[$i]
        $rowNumber = $i + 2
        $name = if ($null -eq $row) { '' } else { [string]$row.VipName }
        if ([string]::IsNullOrWhiteSpace($name)) {
            throw "$FileName row ${rowNumber}: VipName is required."
        }

        $key = $name.Trim().ToLowerInvariant()
        if ($seen.ContainsKey($key)) {
            $firstRow = $seen[$key]
            throw "$FileName row ${rowNumber}: duplicate VipName '$($name.Trim())' (also on row $firstRow). VIP names must be unique."
        }
        $seen[$key] = $rowNumber
    }
}

function Test-SnScoreConfig {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$ScoreConfig,

        [Parameter(Mandatory)]
        [string]$FileName
    )

    if ($ScoreConfig.Count -eq 0) {
        throw "${FileName}: at least one score component is required; weights must sum to 100."
    }

    $weightSum = [decimal]0
    for ($i = 0; $i -lt $ScoreConfig.Count; $i++) {
        $row = $ScoreConfig[$i]
        $rowNumber = $i + 2
        if ([string]::IsNullOrWhiteSpace($row.Component)) {
            throw "$FileName row ${rowNumber}: Component is required."
        }
        $weight = [decimal]0
        if (-not [decimal]::TryParse(
                [string]$row.Weight,
                [System.Globalization.NumberStyles]::Number,
                [System.Globalization.CultureInfo]::InvariantCulture,
                [ref]$weight
            )) {
            throw "$FileName row ${rowNumber}: Weight must be a number; got '$($row.Weight)'."
        }
        $weightSum += $weight
    }

    if ($weightSum -ne ([decimal]100)) {
        throw "${FileName}: weights must sum to 100; current sum is $weightSum."
    }
}
