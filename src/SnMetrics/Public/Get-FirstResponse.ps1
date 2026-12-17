#Requires -Version 7.4
function Get-FirstResponse {
    <#
    .SYNOPSIS
        Picks first-response time, source, and responder for one ticket.

    .DESCRIPTION
        Builds candidates from (a) earliest customer-visible journal comment not authored
        by the caller/requested_for user_name, (b) earliest state change away from New
        (state 1), (c) resolution/close time. Considers sources listed in
        FirstResponseSourceOrder; among available candidates, selects the chronologically
        earliest (order breaks ties).

    .PARAMETER TicketSysId
        Ticket sys_id (element_id / documentkey).

    .PARAMETER TicketType
        Incident or Request.

    .PARAMETER CallerUserName
        caller_id.user_name or requested_for.user_name (excluded as comment author).

    .PARAMETER OpenedAtUtc
        Ticket opened_at (UTC).

    .PARAMETER ResolutionAtUtc
        resolved_at (incident) or closed_at (request).

    .PARAMETER ResolutionByKey
        resolved_by or closed_by sys_id for the resolution candidate.

    .PARAMETER JournalComments
        Rows from journal_comments.csv (element_id, sys_created_on, sys_created_by).

    .PARAMETER StateChanges
        Rows from state_changes.csv (sys_audit or metric_instance shape).

    .PARAMETER SourceOrder
        Ordered source names: comment, state_change, resolution.

    .PARAMETER UserNameToSysId
        Map of user_name → sys_id (roster) for FirstResponderKey on comments/audit user.

    .PARAMETER Settings
        Settings with TimeZoneId for Eastern conversion.

    .EXAMPLE
        Get-FirstResponse -TicketSysId $id -TicketType Incident -CallerUserName 'jsmith' ...
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$TicketSysId,

        [Parameter(Mandatory)]
        [ValidateSet('Incident', 'Request')]
        [string]$TicketType,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$CallerUserName,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$OpenedAtUtc,

        [Parameter()]
        [AllowNull()]
        [Nullable[datetime]]$ResolutionAtUtc,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$ResolutionByKey,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$JournalComments = @(),

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$StateChanges = @(),

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [string[]]$SourceOrder = @('comment', 'state_change', 'resolution'),

        [Parameter()]
        [AllowNull()]
        [hashtable]$UserNameToSysId = @{},

        [Parameter(Mandatory)]
        [pscustomobject]$Settings
    )

    $order = @($SourceOrder | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    if ($order.Count -eq 0) {
        $order = @('comment', 'state_change', 'resolution')
    }

    $candidates = @{}

    if ($order -contains 'comment') {
        $caller = if ($null -eq $CallerUserName) { '' } else { $CallerUserName.Trim() }
        $commentHits = @()
        foreach ($row in @($JournalComments)) {
            $elementId = Get-SnRowProperty -Row $row -Name 'element_id'
            if ($elementId -ne $TicketSysId) { continue }

            $author = Get-SnRowProperty -Row $row -Name 'sys_created_by'
            if (-not [string]::IsNullOrWhiteSpace($caller) -and
                -not [string]::IsNullOrWhiteSpace($author) -and
                $author.Trim().Equals($caller, [System.StringComparison]::OrdinalIgnoreCase)) {
                continue
            }

            $created = ConvertFrom-SnDateTime -Value (Get-SnRowProperty -Row $row -Name 'sys_created_on')
            if ($null -eq $created) { continue }

            $responder = $null
            if (-not [string]::IsNullOrWhiteSpace($author) -and $UserNameToSysId.ContainsKey($author.Trim())) {
                $responder = [string]$UserNameToSysId[$author.Trim()]
            }

            $commentHits += [pscustomobject]@{
                AtUtc         = [datetime]$created
                ResponderKey  = $responder
            }
        }

        if ($commentHits.Count -gt 0) {
            $bestComment = $commentHits | Sort-Object AtUtc | Select-Object -First 1
            $candidates['comment'] = $bestComment
        }
    }

    if ($order -contains 'state_change') {
        $stateHits = @()
        foreach ($row in @($StateChanges)) {
            $docKey = Get-SnRowProperty -Row $row -Name 'documentkey'
            if ([string]::IsNullOrWhiteSpace($docKey)) {
                $docKey = Get-SnRowProperty -Row $row -Name 'id'
            }
            if ($docKey -ne $TicketSysId) { continue }

            $oldValue = Get-SnRowProperty -Row $row -Name 'oldvalue'
            $newValue = Get-SnRowProperty -Row $row -Name 'newvalue'
            if ([string]::IsNullOrWhiteSpace($newValue)) {
                $newValue = Get-SnRowProperty -Row $row -Name 'field_value'
            }

            # Away from New (state 1): new value not 1, and old was 1 when present.
            if ([string]::IsNullOrWhiteSpace($newValue) -or $newValue.Trim() -eq '1') {
                continue
            }
            if (-not [string]::IsNullOrWhiteSpace($oldValue) -and $oldValue.Trim() -ne '1') {
                continue
            }

            $changedText = Get-SnRowProperty -Row $row -Name 'sys_created_on'
            if ([string]::IsNullOrWhiteSpace($changedText)) {
                $changedText = Get-SnRowProperty -Row $row -Name 'start'
            }
            $changedAt = ConvertFrom-SnDateTime -Value $changedText
            if ($null -eq $changedAt) { continue }

            $userName = Get-SnRowProperty -Row $row -Name 'user'
            $responder = $null
            if (-not [string]::IsNullOrWhiteSpace($userName) -and $UserNameToSysId.ContainsKey($userName.Trim())) {
                $responder = [string]$UserNameToSysId[$userName.Trim()]
            }

            $stateHits += [pscustomobject]@{
                AtUtc        = [datetime]$changedAt
                ResponderKey = $responder
            }
        }

        if ($stateHits.Count -gt 0) {
            $bestState = $stateHits | Sort-Object AtUtc | Select-Object -First 1
            $candidates['state_change'] = $bestState
        }
    }

    if ($order -contains 'resolution' -and $null -ne $ResolutionAtUtc) {
        $candidates['resolution'] = [pscustomobject]@{
            AtUtc        = [datetime]$ResolutionAtUtc
            ResponderKey = if ([string]::IsNullOrWhiteSpace($ResolutionByKey)) { $null } else { $ResolutionByKey.Trim() }
        }
    }

    if ($candidates.Count -eq 0) {
        return [pscustomobject]@{
            FirstResponseAtUtc    = $null
            FirstResponseAtET     = $null
            FirstResponseSource   = $null
            FirstResponderKey     = $null
        }
    }

    $ranked = @()
    for ($i = 0; $i -lt $order.Count; $i++) {
        $name = $order[$i]
        if ($candidates.ContainsKey($name)) {
            $ranked += [pscustomobject]@{
                Source       = $name
                AtUtc        = $candidates[$name].AtUtc
                ResponderKey = $candidates[$name].ResponderKey
                OrderIndex   = $i
            }
        }
    }

    $winner = $ranked | Sort-Object AtUtc, OrderIndex | Select-Object -First 1
    $tzId = [string]$Settings.TimeZoneId
    $atEt = ConvertTo-SnEasternDateTime -UtcDateTime $winner.AtUtc -TimeZoneId $tzId

    return [pscustomobject]@{
        FirstResponseAtUtc  = $winner.AtUtc
        FirstResponseAtET   = $atEt
        FirstResponseSource = [string]$winner.Source
        FirstResponderKey   = $winner.ResponderKey
    }
}
