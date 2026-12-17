#Requires -Version 7.4
function Get-SnStateChangeSource {
    <#
    .SYNOPSIS
        Chooses sys_audit or metric_instance from access.json for state-change extract.

    .DESCRIPTION
        Returns 'sys_audit', 'metric_instance', or $null when neither is readable.
        Missing access.json yields $null and a warning.

    .PARAMETER AccessPath
        Path to data/state/access.json from Test-SnAccess.

    .EXAMPLE
        Get-SnStateChangeSource -AccessPath ./data/state/access.json
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$AccessPath
    )

    if (-not (Test-Path -LiteralPath $AccessPath)) {
        Write-SnLog -Level WARN -Message "access.json not found at $AccessPath; skipping state-change extract."
        return $null
    }

    $entries = @(Get-Content -LiteralPath $AccessPath -Raw -Encoding utf8 | ConvertFrom-Json)
    $byTable = @{}
    foreach ($entry in $entries) {
        if ($entry.PSObject.Properties['Table']) {
            $byTable[[string]$entry.Table] = $entry
        }
    }

    $audit = $byTable['sys_audit']
    if ($null -ne $audit -and [bool]$audit.Readable) {
        return 'sys_audit'
    }

    $metric = $byTable['metric_instance']
    if ($null -ne $metric -and [bool]$metric.Readable) {
        return 'metric_instance'
    }

    Write-SnLog -Level WARN -Message 'Neither sys_audit nor metric_instance is readable in access.json; skipping state-change extract.'
    return $null
}
