#Requires -Version 7.4
function Resolve-SnPersonKey {
    <#
    .SYNOPSIS
        Normalizes a ServiceNow person reference to a sys_id when possible.

    .DESCRIPTION
        Table API rows store sys_id in opened_by / assigned_to / resolved_by / closed_by.
        list.do CSV exports often put the display name in those same columns. Maps display
        names (and user_name) to sys_id via -PersonToSysId so FactTicket role keys match
        DimAgent[AgentKey] for TREATAS. Strips a trailing " (inactive)" suffix before lookup.
        Values that already look like a 32-character hex sys_id are returned unchanged.
        Unmapped values are returned trimmed (caller may keep them for non-roster people).

    .PARAMETER Value
        Raw person field (sys_id or display name).

    .PARAMETER PersonToSysId
        Case-insensitive map of AgentName / user_name → sys_id (roster and optional sys_user).

    .EXAMPLE
        Resolve-SnPersonKey -Value 'Billy Staton' -PersonToSysId $map
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Value,

        [Parameter()]
        [AllowNull()]
        [hashtable]$PersonToSysId
    )

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    $text = $Value.Trim()
    if ($text -match '^[0-9a-fA-F]{32}$') {
        return $text
    }

    if ($null -eq $PersonToSysId -or $PersonToSysId.Count -eq 0) {
        return $text
    }

    if ($PersonToSysId.ContainsKey($text)) {
        return [string]$PersonToSysId[$text]
    }

    $inactive = [regex]::Match($text, '^(?i)(.+?)\s+\(inactive\)\s*$')
    if ($inactive.Success) {
        $baseName = $inactive.Groups[1].Value.Trim()
        if ($PersonToSysId.ContainsKey($baseName)) {
            return [string]$PersonToSysId[$baseName]
        }
    }

    return $text
}
