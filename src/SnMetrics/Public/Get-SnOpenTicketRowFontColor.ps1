#Requires -Version 7.4
function Get-SnOpenTicketRowFontColor {
    <#
    .SYNOPSIS
        Returns the table-row font color for an open ticket.

    .DESCRIPTION
        Row font stays Deep Blue #0B1D47 for every state and every
        business-day age. Age coloring is applied as the row background,
        not the font. Age is the dashboard business-day age: the
        BusinessDayIndex of the backlog as-of date minus the BusinessDayIndex
        of the opened date.

    .PARAMETER State
        Ticket state label. Accepted so font and background rules share the
        same inputs. Font color does not change with state.

    .PARAMETER BusinessDaysOpen
        Business-day age using the Aged Backlog definition. Font color does
        not change with age.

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

    return '#0B1D47'
}
