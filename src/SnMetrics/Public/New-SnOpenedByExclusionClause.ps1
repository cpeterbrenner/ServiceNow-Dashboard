#Requires -Version 7.4
function New-SnOpenedByExclusionClause {
    <#
    .SYNOPSIS
        Builds the ServiceNow encoded-query clause that excludes one opener name.

    .DESCRIPTION
        Returns ^opened_by.name!=&lt;name&gt;. Empty input returns an empty string.
        The name cannot contain ^ or = because those characters break encoded queries.

    .PARAMETER OpenedByExcludeName
        Display name to exclude, for example Guest Guest.

    .EXAMPLE
        New-SnOpenedByExclusionClause -OpenedByExcludeName 'Guest Guest'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [string]$OpenedByExcludeName
    )

    if ([string]::IsNullOrWhiteSpace($OpenedByExcludeName)) {
        return ''
    }

    $name = $OpenedByExcludeName.Trim()
    if ($name -match '[\^=]') {
        throw "OpenedByExcludeName '$name' contains characters that are not safe in an encoded query."
    }

    return "^opened_by.name!=$name"
}
