#Requires -Version 7.4
function Resolve-SnDataRoot {
    <#
    .SYNOPSIS
        Resolves settings.DataRoot to an absolute path under the repo when relative.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Settings,

        [Parameter()]
        [string]$DataRoot
    )

    if (-not [string]::IsNullOrWhiteSpace($DataRoot)) {
        if (-not [System.IO.Path]::IsPathRooted($DataRoot)) {
            $DataRoot = Join-Path $script:SnMetricsRepoRoot $DataRoot
        }
        return [System.IO.Path]::GetFullPath($DataRoot)
    }

    $root = [string]$Settings.DataRoot
    if ([string]::IsNullOrWhiteSpace($root)) {
        $root = './data'
    }
    if (-not [System.IO.Path]::IsPathRooted($root)) {
        $root = Join-Path $script:SnMetricsRepoRoot $root
    }
    return [System.IO.Path]::GetFullPath($root)
}
