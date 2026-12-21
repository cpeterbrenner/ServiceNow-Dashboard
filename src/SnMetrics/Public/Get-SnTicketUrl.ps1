#Requires -Version 7.4
function Get-SnTicketUrl {
    <#
    .SYNOPSIS
        Builds the ServiceNow record URL for an incident or requested item.

    .DESCRIPTION
        Uses the instance base URL from config, the ticket type, and the sys_id.
        Incidents open incident.do. Requested items open sc_req_item.do. The
        record path is wrapped in nav_to.do so the link opens inside the
        ServiceNow UI. Trailing slashes on the instance URL are removed.

    .PARAMETER InstanceUrl
        ServiceNow instance base URL, read from config/settings.json. Do not hard-code the instance.

    .PARAMETER TicketType
        Incident or Request.

    .PARAMETER TicketKey
        ServiceNow sys_id of the incident or requested item.

    .EXAMPLE
        Get-SnTicketUrl -InstanceUrl $Settings.InstanceUrl -TicketType Incident -TicketKey $sysId
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$InstanceUrl,

        [Parameter(Mandatory)]
        [ValidateSet('Incident', 'Request')]
        [string]$TicketType,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$TicketKey
    )

    $base = $InstanceUrl.Trim().TrimEnd('/')
    $parsed = $null
    $parsedOk = [uri]::TryCreate($base, [System.UriKind]::Absolute, [ref]$parsed)
    if (-not $parsedOk -or $null -eq $parsed -or ($parsed.Scheme -ne 'https' -and $parsed.Scheme -ne 'http')) {
        throw 'InstanceUrl must be an absolute http or https URL.'
    }

    $recordPage = if ($TicketType -eq 'Incident') { 'incident.do' } else { 'sc_req_item.do' }
    $recordPath = '{0}?sys_id={1}' -f $recordPage, $TicketKey.Trim()
    $escaped = [uri]::EscapeDataString($recordPath)
    return '{0}/nav_to.do?uri={1}' -f $base, $escaped
}
