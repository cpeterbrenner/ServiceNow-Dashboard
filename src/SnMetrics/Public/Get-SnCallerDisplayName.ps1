#Requires -Version 7.4
function Get-SnCallerDisplayName {
    <#
    .SYNOPSIS
        Returns the display name of the person a ticket is for.

    .DESCRIPTION
        Incidents use caller_id; Requested Items use requested_for. Prefers the
        .name dot-walk from the Table API. When list.do stores the display name in
        the reference field, that value is used if it is not a 32-character sys_id.
        Strips a trailing " (inactive)" suffix. Returns $null when no name is available.

    .PARAMETER Row
        Raw incident or sc_req_item row.

    .PARAMETER TicketType
        Incident or Request.

    .EXAMPLE
        Get-SnCallerDisplayName -Row $row -TicketType Incident
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [object]$Row,

        [Parameter(Mandatory)]
        [ValidateSet('Incident', 'Request')]
        [string]$TicketType
    )

    if ($null -eq $Row) {
        return $null
    }

    $nameField = if ($TicketType -eq 'Incident') { 'caller_id.name' } else { 'requested_for.name' }
    $valueField = if ($TicketType -eq 'Incident') { 'caller_id' } else { 'requested_for' }

    $name = Get-SnRowProperty -Row $Row -Name $nameField
    if ([string]::IsNullOrWhiteSpace($name)) {
        $raw = Get-SnRowProperty -Row $Row -Name $valueField
        if ([string]::IsNullOrWhiteSpace($raw)) {
            return $null
        }
        $raw = $raw.Trim()
        if ($raw -match '^[0-9a-fA-F]{32}$') {
            return $null
        }
        $name = $raw
    }

    $text = $name.Trim()
    $inactive = [regex]::Match($text, '^(?i)(.+?)\s+\(inactive\)\s*$')
    if ($inactive.Success) {
        $text = $inactive.Groups[1].Value.Trim()
    }

    if ([string]::IsNullOrWhiteSpace($text)) {
        return $null
    }

    return $text
}
