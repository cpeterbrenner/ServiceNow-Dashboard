#Requires -Version 7.4
function Test-SnOpenedByExcluded {
    <#
    .SYNOPSIS
        Returns true when a ticket was opened by the excluded user.

    .DESCRIPTION
        Matches opened_by.name, and opened_by when list.do CSV stores the display
        name there. Comparison is case-insensitive. Empty opener values are kept.

    .PARAMETER Row
        Raw incident or sc_req_item row.

    .PARAMETER OpenedByExcludeName
        Display name to exclude, for example Guest Guest.

    .EXAMPLE
        Test-SnOpenedByExcluded -Row $row -OpenedByExcludeName 'Guest Guest'
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter()]
        [AllowNull()]
        [object]$Row,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$OpenedByExcludeName
    )

    if ($null -eq $Row) {
        return $false
    }

    $exclude = $OpenedByExcludeName.Trim()
    foreach ($field in @('opened_by.name', 'opened_by')) {
        $value = Get-SnRowProperty -Row $Row -Name $field
        if (-not [string]::IsNullOrWhiteSpace($value) -and
            $value.Trim().Equals($exclude, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }

    return $false
}
