#Requires -Version 7.4
function Merge-SnRawRecords {
    <#
    .SYNOPSIS
        Upserts raw extract rows by sys_id; latest timestamp wins.

    .DESCRIPTION
        Merges Incoming into Existing keyed by -KeyProperty (default sys_id).
        When both sides have the same key, the row with the later sys_updated_on
        (falling back to sys_created_on) is kept. New keys are appended. Rows
        without a key are skipped.

    .PARAMETER Existing
        Rows already on disk (may be empty).

    .PARAMETER Incoming
        Newly extracted rows.

    .PARAMETER KeyProperty
        Unique key property name (default sys_id).

    .PARAMETER TimestampProperty
        Timestamp used to decide the winner (default sys_updated_on).

    .EXAMPLE
        Merge-SnRawRecords -Existing $old -Incoming $new
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$Existing = @(),

        [Parameter()]
        [AllowEmptyCollection()]
        [AllowNull()]
        [object[]]$Incoming = @(),

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$KeyProperty = 'sys_id',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]$TimestampProperty = 'sys_updated_on'
    )

    $map = [ordered]@{}

    foreach ($row in @($Existing)) {
        if ($null -eq $row) { continue }
        if (-not $row.PSObject.Properties[$KeyProperty]) { continue }
        $key = [string]$row.$KeyProperty
        if ([string]::IsNullOrWhiteSpace($key)) { continue }
        $map[$key] = $row
    }

    foreach ($row in @($Incoming)) {
        if ($null -eq $row) { continue }
        if (-not $row.PSObject.Properties[$KeyProperty]) { continue }
        $key = [string]$row.$KeyProperty
        if ([string]::IsNullOrWhiteSpace($key)) { continue }

        if (-not $map.Contains($key)) {
            $map[$key] = $row
            continue
        }

        $cmp = Compare-SnRowTimestamp -Existing $map[$key] -Incoming $row `
            -TimestampProperty $TimestampProperty
        if ($cmp -ge 0) {
            $map[$key] = $row
        }
    }

    # Preserve empty and single-element arrays (pipeline would unwrap them otherwise).
    $values = [object[]]::new($map.Count)
    $i = 0
    foreach ($value in $map.Values) {
        $values[$i++] = $value
    }
    Write-Output -NoEnumerate $values
}
