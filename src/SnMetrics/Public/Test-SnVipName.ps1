#Requires -Version 7.4
function Test-SnVipName {
    <#
    .SYNOPSIS
        Returns true when a caller display name is on the VIP list.

    .DESCRIPTION
        Compares the caller name to config/vip.csv VipName values. Matching is
        trimmed and case-insensitive. Blank caller names and an empty VIP list
        are not matches.

    .PARAMETER CallerName
        Display name of the incident caller or request requested_for.

    .PARAMETER VipUsers
        Rows from vip.csv with a VipName column.

    .EXAMPLE
        Test-SnVipName -CallerName 'Jane Doe' -VipUsers $config.VipUsers
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyString()]
        [string]$CallerName,

        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$VipUsers
    )

    if ([string]::IsNullOrWhiteSpace($CallerName)) {
        return $false
    }
    if ($null -eq $VipUsers -or $VipUsers.Count -eq 0) {
        return $false
    }

    $needle = $CallerName.Trim()
    foreach ($row in $VipUsers) {
        if ($null -eq $row) {
            continue
        }
        $vipName = [string]$row.VipName
        if ([string]::IsNullOrWhiteSpace($vipName)) {
            continue
        }
        if ($vipName.Trim().Equals($needle, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }

    return $false
}
