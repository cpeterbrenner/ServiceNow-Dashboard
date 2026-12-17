#Requires -Version 7.4
function Resolve-SnExtractMode {
    <#
    .SYNOPSIS
        Resolves Auto extract mode to Full or Incremental from watermarks.json.

    .DESCRIPTION
        Auto becomes Full when data/state/watermarks.json is missing; otherwise
        Incremental. Explicit Full or Incremental is returned unchanged.

    .PARAMETER Mode
        Requested mode: Auto, Full, or Incremental.

    .PARAMETER WatermarksPath
        Full path to watermarks.json.

    .EXAMPLE
        Resolve-SnExtractMode -Mode Auto -WatermarksPath ./data/state/watermarks.json
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateSet('Auto', 'Full', 'Incremental')]
        [string]$Mode,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$WatermarksPath
    )

    if ($Mode -ne 'Auto') {
        return $Mode
    }

    if (Test-Path -LiteralPath $WatermarksPath) {
        return 'Incremental'
    }

    return 'Full'
}
