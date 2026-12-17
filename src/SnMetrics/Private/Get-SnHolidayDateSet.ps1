#Requires -Version 7.4
function Get-SnHolidayDateSet {
    <#
    .SYNOPSIS
        Builds a HashSet of holiday date strings (yyyy-MM-dd) from config holiday rows.
    #>
    [CmdletBinding()]
    [OutputType([System.Collections.Generic.HashSet[string]])]
    param(
        [Parameter()]
        [AllowNull()]
        [AllowEmptyCollection()]
        [object[]]$Holidays = @()
    )

    $set = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )

    foreach ($item in @($Holidays)) {
        if ($null -eq $item) { continue }

        $dateText = $null
        if ($item -is [datetime]) {
            $dateText = $item.ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
        }
        elseif ($item -is [string]) {
            $dateText = $item.Trim()
        }
        elseif ($item.PSObject.Properties['Date']) {
            $dateText = [string]$item.Date
        }

        if ([string]::IsNullOrWhiteSpace($dateText)) { continue }

        # Normalize to date-only when a longer ISO string is supplied.
        if ($dateText.Length -ge 10) {
            $dateText = $dateText.Substring(0, 10)
        }
        [void]$set.Add($dateText)
    }

    # Comma operator prevents PowerShell from enumerating the HashSet on return
    # (an empty set would otherwise become $null).
    return , $set
}
