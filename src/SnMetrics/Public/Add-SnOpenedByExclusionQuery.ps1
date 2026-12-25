#Requires -Version 7.4
function Add-SnOpenedByExclusionQuery {
    <#
    .SYNOPSIS
        Adds the Guest Guest exclusion to a ticket query, keeping descriptions that contain the keep phrase.

    .DESCRIPTION
        Appends ^opened_by.name!=<name> and, when a keep short description is set,
        a second ^NQ query for that opener and short_descriptionLIKE%<phrase>%.
        The second query repeats the original scope so the exception cannot pull
        tickets outside it. Empty opener name returns the original query.

    .PARAMETER Query
        Encoded ticket query before the opener exclusion.

    .PARAMETER OpenedByExcludeName
        Display name to exclude, for example Guest Guest.

    .PARAMETER KeepShortDescription
        Short description phrase that stays in scope when the opener matches.
        The query uses short_descriptionLIKE%<phrase>%.

    .EXAMPLE
        Add-SnOpenedByExclusionQuery -Query $query -OpenedByExcludeName 'Guest Guest' `
            -KeepShortDescription 'BSP New Hire Equipment Request'
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Query,

        [Parameter()]
        [string]$OpenedByExcludeName,

        [Parameter()]
        [string]$KeepShortDescription
    )

    $base = $Query.Trim()
    $excludeClause = New-SnOpenedByExclusionClause -OpenedByExcludeName $OpenedByExcludeName
    if ([string]::IsNullOrWhiteSpace($excludeClause)) {
        return $base
    }

    $excluded = "$base$excludeClause"
    if ([string]::IsNullOrWhiteSpace($KeepShortDescription)) {
        return $excluded
    }

    $keep = $KeepShortDescription.Trim()
    if ($keep -match '[\^=%]') {
        throw "KeepShortDescription '$keep' contains characters that are not safe in an encoded query."
    }

    $name = $OpenedByExcludeName.Trim()
    return "$excluded^NQ$base^opened_by.name=$name^short_descriptionLIKE%$keep%"
}
