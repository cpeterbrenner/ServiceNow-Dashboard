#Requires -Version 7.4
function ConvertTo-SnTicketStateLabel {
    <#
    .SYNOPSIS
        Converts a Table API ticket state code to the list.do display label.

    .DESCRIPTION
        Browser list.do extracts store state labels. The Table API returns choice
        values. Aged Backlog keeps a ticket unless State is a closed label, so a
        looked-up closed ticket must be stored as Closed, Resolved, or the matching
        request label. Labels that are already text are returned unchanged. Unknown
        numeric open states are returned unchanged.

    .PARAMETER TicketType
        Incident or Request.

    .PARAMETER State
        State code or label from ServiceNow.

    .EXAMPLE
        ConvertTo-SnTicketStateLabel -TicketType Incident -State '7'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Incident', 'Request')]
        [string]$TicketType,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [object]$State
    )

    if ($null -eq $State) {
        return ''
    }

    $text = ([string]$State).Trim()
    if ([string]::IsNullOrWhiteSpace($text)) {
        return ''
    }

    if ($TicketType -eq 'Incident') {
        switch ($text) {
            '6' { return 'Resolved' }
            '7' { return 'Closed' }
            '8' { return 'Canceled' }
            default { return $text }
        }
    }

    switch ($text) {
        '3' { return 'Closed Complete' }
        '4' { return 'Closed Incomplete' }
        '7' { return 'Closed Skipped' }
        default { return $text }
    }
}
