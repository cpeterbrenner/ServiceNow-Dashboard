#Requires -Version 7.4
function Compare-SnRowTimestamp {
    <#
    .SYNOPSIS
        Compares two rows by a timestamp property for merge upserts.
    .DESCRIPTION
        Returns 1 when Incoming is newer or equal (should replace Existing),
        -1 when Existing is newer, 0 when neither has a usable timestamp
        (caller treats as Incoming wins).
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param(
        [Parameter(Mandatory)]
        [object]$Existing,

        [Parameter(Mandatory)]
        [object]$Incoming,

        [Parameter()]
        [string]$TimestampProperty = 'sys_updated_on'
    )

    $existingRaw = $null
    $incomingRaw = $null
    if ($Existing.PSObject.Properties[$TimestampProperty]) {
        $existingRaw = [string]$Existing.$TimestampProperty
    }
    if ($Incoming.PSObject.Properties[$TimestampProperty]) {
        $incomingRaw = [string]$Incoming.$TimestampProperty
    }

    # Fall back to sys_created_on when sys_updated_on is absent (journal/audit).
    if ([string]::IsNullOrWhiteSpace($existingRaw) -and $TimestampProperty -eq 'sys_updated_on' `
            -and $Existing.PSObject.Properties['sys_created_on']) {
        $existingRaw = [string]$Existing.sys_created_on
    }
    if ([string]::IsNullOrWhiteSpace($incomingRaw) -and $TimestampProperty -eq 'sys_updated_on' `
            -and $Incoming.PSObject.Properties['sys_created_on']) {
        $incomingRaw = [string]$Incoming.sys_created_on
    }

    $existingTs = ConvertFrom-SnDateTime -Value $existingRaw
    $incomingTs = ConvertFrom-SnDateTime -Value $incomingRaw

    if ($null -eq $existingTs -and $null -eq $incomingTs) {
        return 1
    }
    if ($null -eq $existingTs) {
        return 1
    }
    if ($null -eq $incomingTs) {
        return -1
    }
    if ($incomingTs -ge $existingTs) {
        return 1
    }
    return -1
}
