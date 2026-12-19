#Requires -Version 7.4
function Get-SnAssigneeDisplayName {
    <#
    .SYNOPSIS
        Returns the display name of the person a ticket is assigned to.

    .DESCRIPTION
        Prefers assigned_to.name from the Table API. When list.do stores the display
        name in assigned_to, that value is used if it is not a 32-character sys_id.
        Strips a trailing " (inactive)" suffix. If only a sys_id is available, looks
        up the name in -SysIdToName (roster and optional sys_user). Returns $null when
        no name is available so reports do not fall back to a sys_id.

    .PARAMETER Row
        Raw incident or sc_req_item row.

    .PARAMETER SysIdToName
        Optional case-insensitive map of user sys_id to display name.

    .EXAMPLE
        Get-SnAssigneeDisplayName -Row $row
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [object]$Row,

        [Parameter()]
        [AllowNull()]
        [hashtable]$SysIdToName
    )

    if ($null -eq $Row) {
        return $null
    }

    $candidates = @(
        (Get-SnRowProperty -Row $Row -Name 'assigned_to.name')
        (Get-SnRowProperty -Row $Row -Name 'assigned_to')
    )

    foreach ($candidate in $candidates) {
        $name = ConvertTo-SnPersonDisplayName -Value $candidate
        if (-not [string]::IsNullOrWhiteSpace($name)) {
            return $name
        }
    }

    $raw = Get-SnRowProperty -Row $Row -Name 'assigned_to'
    if ([string]::IsNullOrWhiteSpace($raw)) {
        $raw = Get-SnRowProperty -Row $Row -Name 'assigned_to.name'
    }
    if ([string]::IsNullOrWhiteSpace($raw) -or $null -eq $SysIdToName -or $SysIdToName.Count -eq 0) {
        return $null
    }

    $key = $raw.Trim()
    if ($SysIdToName.ContainsKey($key)) {
        return (ConvertTo-SnPersonDisplayName -Value ([string]$SysIdToName[$key]))
    }

    return $null
}

function ConvertTo-SnPersonDisplayName {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Value
    )

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return $null
    }

    $text = $Value.Trim()
    if ($text -match '^[0-9a-fA-F]{32}$') {
        return $null
    }

    $inactive = [regex]::Match($text, '^(?i)(.+?)\s+\(inactive\)\s*$')
    if ($inactive.Success) {
        $text = $inactive.Groups[1].Value.Trim()
    }

    if ([string]::IsNullOrWhiteSpace($text) -or $text -match '^[0-9a-fA-F]{32}$') {
        return $null
    }

    return $text
}
