#Requires -Version 7.4
function Wait-SnChromeCsvDownload {
    <#
    .SYNOPSIS
        Waits for a new CSV file to finish downloading in the Chrome Downloads folder.

    .DESCRIPTION
        Same mechanics as the working KPI Export-ServiceNow*.ps1 scripts: ignore paths
        present before the export started, skip while *.crdownload exists, require the
        candidate file size to be stable for one second, then return that FileInfo.

    .PARAMETER DownloadsFolder
        Folder Chrome writes downloads into (typically %USERPROFILE%\Downloads).

    .PARAMETER BeforePaths
        Hashtable or string collection of CSV full paths that existed before the export.

    .PARAMETER StartTime
        Export start time; candidates must have LastWriteTime at or after this instant.

    .PARAMETER TimeoutSec
        Maximum seconds to wait (default 600).

    .PARAMETER PollSeconds
        Sleep between polls (default 2).

    .PARAMETER GetChildItemCommand
        Test seam that replaces Get-ChildItem (Pester mocks).

    .PARAMETER GetItemCommand
        Test seam that replaces Get-Item (Pester mocks).

    .PARAMETER SleepCommand
        Test seam that replaces Start-Sleep (Pester mocks).

    .EXAMPLE
        Wait-SnChromeCsvDownload -DownloadsFolder $env:USERPROFILE\Downloads `
            -BeforePaths $before -StartTime (Get-Date) -TimeoutSec 600
    #>
    [CmdletBinding()]
    [OutputType([System.IO.FileInfo])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$DownloadsFolder,

        [Parameter()]
        [object]$BeforePaths,

        [Parameter(Mandatory)]
        [datetime]$StartTime,

        [Parameter()]
        [ValidateRange(1, 7200)]
        [int]$TimeoutSec = 600,

        [Parameter()]
        [ValidateRange(1, 60)]
        [int]$PollSeconds = 2,

        [Parameter()]
        [scriptblock]$GetChildItemCommand,

        [Parameter()]
        [scriptblock]$GetItemCommand,

        [Parameter()]
        [scriptblock]$SleepCommand
    )

    if (-not (Test-Path -LiteralPath $DownloadsFolder)) {
        throw "Downloads folder not found: $DownloadsFolder"
    }

    $before = @{}
    if ($null -ne $BeforePaths) {
        if ($BeforePaths -is [hashtable] -or $BeforePaths -is [System.Collections.IDictionary]) {
            foreach ($key in $BeforePaths.Keys) {
                $before[[string]$key] = $true
            }
        }
        else {
            foreach ($path in @($BeforePaths)) {
                if (-not [string]::IsNullOrWhiteSpace([string]$path)) {
                    $before[[string]$path] = $true
                }
            }
        }
    }

    if ($null -eq $GetChildItemCommand) {
        $GetChildItemCommand = {
            param($Path, $Filter)
            Get-ChildItem -Path $Path -Filter $Filter -File -ErrorAction SilentlyContinue
        }
    }
    if ($null -eq $GetItemCommand) {
        $GetItemCommand = {
            param($Path)
            Get-Item -LiteralPath $Path
        }
    }
    if ($null -eq $SleepCommand) {
        $SleepCommand = {
            param($Seconds)
            Start-Sleep -Seconds $Seconds
        }
    }

    $deadline = $StartTime.AddSeconds($TimeoutSec)
    $newFile = $null

    while ((Get-Date) -lt $deadline) {
        & $SleepCommand $PollSeconds

        $inProgress = @(& $GetChildItemCommand $DownloadsFolder '*.crdownload')
        if ($inProgress.Count -gt 0) {
            continue
        }

        $candidate = @(
            & $GetChildItemCommand $DownloadsFolder '*.csv' |
                Where-Object {
                    -not $before.ContainsKey($_.FullName) -and $_.LastWriteTime -ge $StartTime
                } |
                Sort-Object LastWriteTime -Descending |
                Select-Object -First 1
        )

        if ($candidate.Count -eq 0 -or $null -eq $candidate[0]) {
            continue
        }

        $file = $candidate[0]
        $size1 = [long]$file.Length
        & $SleepCommand 1
        $size2 = [long]((& $GetItemCommand $file.FullName).Length)
        if ($size1 -eq $size2) {
            $newFile = $file
            break
        }
    }

    if ($null -eq $newFile) {
        throw "No new CSV detected in '$DownloadsFolder' within $TimeoutSec seconds."
    }

    return $newFile
}
