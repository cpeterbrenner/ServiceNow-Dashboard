#Requires -Version 7.4
function Test-SnOpenedByExcluded {
    <#
    .SYNOPSIS
        Returns true when a ticket was opened by the excluded user.

    .DESCRIPTION
        Matches opened_by.name, and opened_by when list.do CSV stores the display
        name there. Comparison is case-insensitive. Empty opener values are kept.
        A matching opener stays in scope when short_description contains
        KeepShortDescription after trim, case-insensitive.

    .PARAMETER Row
        Raw incident or sc_req_item row.

    .PARAMETER OpenedByExcludeName
        Display name to exclude, for example Guest Guest.

    .PARAMETER KeepShortDescription
        Short description phrase that keeps a matching opener in scope.
        Default BSP New Hire Equipment Request.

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
        [string]$OpenedByExcludeName,

        [Parameter()]
        [string]$KeepShortDescription = 'BSP New Hire Equipment Request'
    )

    if ($null -eq $Row) {
        return $false
    }

    $exclude = $OpenedByExcludeName.Trim()
    $openerMatched = $false
    foreach ($field in @('opened_by.name', 'opened_by')) {
        $value = Get-SnRowProperty -Row $Row -Name $field
        if (-not [string]::IsNullOrWhiteSpace($value) -and
            $value.Trim().Equals($exclude, [System.StringComparison]::OrdinalIgnoreCase)) {
            $openerMatched = $true
            break
        }
    }

    if (-not $openerMatched) {
        return $false
    }

    if (-not [string]::IsNullOrWhiteSpace($KeepShortDescription)) {
        $shortDescription = Get-SnRowProperty -Row $Row -Name 'short_description'
        if (-not [string]::IsNullOrWhiteSpace($shortDescription) -and
            $shortDescription.IndexOf(
                $KeepShortDescription.Trim(),
                [System.StringComparison]::OrdinalIgnoreCase
            ) -ge 0) {
            return $false
        }
    }

    return $true
}
