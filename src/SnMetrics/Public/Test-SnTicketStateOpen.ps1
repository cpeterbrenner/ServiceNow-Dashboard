#Requires -Version 7.4
function Test-SnTicketStateOpen {
    <#
    .SYNOPSIS
        Returns true when a stored ticket state is still open for backlog lists.

    .DESCRIPTION
        Matches the Aged Backlog closed-state labels, and the Table API codes that
        map to those labels. Blank state is treated as open so a stored row is not
        ignored.

    .PARAMETER TicketType
        Incident or Request.

    .PARAMETER State
        Stored state label or code.

    .EXAMPLE
        Test-SnTicketStateOpen -TicketType Incident -State 'Work in progress'
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Incident', 'Request')]
        [string]$TicketType,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [object]$State
    )

    $label = ConvertTo-SnTicketStateLabel -TicketType $TicketType -State $State
    if ([string]::IsNullOrWhiteSpace($label)) {
        return $true
    }

    $closed = @(
        'Closed',
        'Resolved',
        'Closed Complete',
        'Fulfilled',
        'Closed Incomplete',
        'Closed Skipped',
        'Cancelled',
        'Canceled'
    )
    foreach ($name in $closed) {
        if ([string]::Equals($label, $name, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $false
        }
    }
    return $true
}
