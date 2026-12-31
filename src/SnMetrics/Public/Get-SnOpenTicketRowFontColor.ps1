#Requires -Version 7.4
function Get-SnOpenTicketRowFontColor {
    <#
    .SYNOPSIS
        Returns the table-row font color for an open ticket based on business-day age.

    .DESCRIPTION
        Colors a row only when State is exactly Open. Other states, including
        Assigned, Work in progress, and Waiting for response, keep the normal
        Deep Blue font color. Age is the dashboard business-day age: the
        BusinessDayIndex of the backlog as-of date minus the BusinessDayIndex
        of the opened date. Five or more business days uses the ASSA ABLOY
        custom color #FF715B. Ten or more business days uses #B55041. The
        10-day color wins over the 5-day color.

    .PARAMETER State
        Ticket state label. Coloring applies only when this is exactly Open.

    .PARAMETER BusinessDaysOpen
        Business-day age using the Aged Backlog definition. Blank or
        non-numeric values keep the normal font color.

    .EXAMPLE
        Get-SnOpenTicketRowFontColor -State 'Open' -BusinessDaysOpen 5
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$State,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [object]$BusinessDaysOpen
    )

    $defaultColor = '#0B1D47'
    $fiveDayColor = '#FF715B'
    $tenDayColor = '#B55041'

    if (-not [string]::Equals($State, 'Open', [System.StringComparison]::Ordinal)) {
        return $defaultColor
    }

    if ($null -eq $BusinessDaysOpen) {
        return $defaultColor
    }

    $ageText = [string]$BusinessDaysOpen
    if ([string]::IsNullOrWhiteSpace($ageText)) {
        return $defaultColor
    }

    $age = 0
    if (-not [int]::TryParse($ageText, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$age)) {
        return $defaultColor
    }

    if ($age -ge 10) {
        return $tenDayColor
    }

    if ($age -ge 5) {
        return $fiveDayColor
    }

    return $defaultColor
}
