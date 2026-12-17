#Requires -Version 7.4
function Invoke-SnListDoCsvExport {
    <#
    .SYNOPSIS
        Downloads a ServiceNow table via Chrome list.do?CSV (KPI export pattern).

    .DESCRIPTION
        Builds the list.do CSV URL, opens it in Chrome with a dedicated user-data-dir
        (so the interactive login from Request-SnChromeLogin is reused), waits for the
        Downloads folder to receive a finished CSV, moves it to -DestinationPath, and
        returns normalized row objects.

    .PARAMETER InstanceUrl
        ServiceNow instance base URL.

    .PARAMETER Table
        Table name (incident, sc_req_item, core_company, …).

    .PARAMETER Query
        Unescaped sysparm_query.

    .PARAMETER Fields
        sysparm_fields list (string or array).

    .PARAMETER DestinationPath
        Where to move the downloaded CSV (for example data/raw/incident.csv staging).

    .PARAMETER ChromePath
        Optional chrome.exe path.

    .PARAMETER ProfileDirectory
        Chrome --user-data-dir. Defaults to %LOCALAPPDATA%\SnMetrics\ChromeProfile.

    .PARAMETER DownloadsFolder
        Chrome download folder. Defaults to %USERPROFILE%\Downloads.

    .PARAMETER TimeoutSec
        Download wait timeout (default 600).

    .PARAMETER StartProcessCommand
        Test seam replacing Start-Process.

    .PARAMETER WaitCommand
        Test seam replacing Wait-SnChromeCsvDownload.

    .EXAMPLE
        Invoke-SnListDoCsvExport -InstanceUrl $url -Table incident -Query $q `
            -Fields (Get-SnExtractFieldList -Table incident) -DestinationPath $path
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$InstanceUrl,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Table,

        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Query,

        [Parameter(Mandatory)]
        [object]$Fields,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$DestinationPath,

        [Parameter()]
        [string]$ChromePath,

        [Parameter()]
        [string]$ProfileDirectory,

        [Parameter()]
        [string]$DownloadsFolder,

        [Parameter()]
        [ValidateRange(1, 7200)]
        [int]$TimeoutSec = 600,

        [Parameter()]
        [scriptblock]$StartProcessCommand,

        [Parameter()]
        [scriptblock]$WaitCommand
    )

    $chromeExe = Resolve-SnChromePath -ChromePath $ChromePath

    if ([string]::IsNullOrWhiteSpace($ProfileDirectory)) {
        $ProfileDirectory = Join-Path $env:LOCALAPPDATA 'SnMetrics\ChromeProfile'
    }
    if (-not (Test-Path -LiteralPath $ProfileDirectory)) {
        New-Item -ItemType Directory -Path $ProfileDirectory -Force | Out-Null
    }

    if ([string]::IsNullOrWhiteSpace($DownloadsFolder)) {
        $DownloadsFolder = Join-Path $env:USERPROFILE 'Downloads'
    }
    if (-not (Test-Path -LiteralPath $DownloadsFolder)) {
        New-Item -ItemType Directory -Path $DownloadsFolder -Force | Out-Null
    }

    $exportUrl = New-SnListDoExportUrl -InstanceUrl $InstanceUrl -Table $Table -Query $Query -Fields $Fields
    Write-SnLog -Level INFO -Message "Opening list.do CSV export for $Table in Chrome"

    $before = @{}
    Get-ChildItem -Path $DownloadsFolder -Filter '*.csv' -File -ErrorAction SilentlyContinue |
        ForEach-Object { $before[$_.FullName] = $true }

    $startTime = Get-Date
    $chromeArgs = @(
        "--user-data-dir=$ProfileDirectory"
        '--no-first-run'
        '--no-default-browser-check'
        $exportUrl
    )

    if ($null -eq $StartProcessCommand) {
        $StartProcessCommand = {
            param($FilePath, $ArgumentList)
            Start-Process -FilePath $FilePath -ArgumentList $ArgumentList | Out-Null
        }
    }

    & $StartProcessCommand $chromeExe $chromeArgs

    if ($null -eq $WaitCommand) {
        $WaitCommand = {
            param(
                $DownloadsFolder,
                $BeforePaths,
                $StartTime,
                $TimeoutSec
            )
            Wait-SnChromeCsvDownload -DownloadsFolder $DownloadsFolder -BeforePaths $BeforePaths `
                -StartTime $StartTime -TimeoutSec $TimeoutSec
        }
    }

    $downloaded = & $WaitCommand $DownloadsFolder $before $startTime $TimeoutSec

    $destDir = Split-Path -Parent $DestinationPath
    if (-not [string]::IsNullOrWhiteSpace($destDir) -and -not (Test-Path -LiteralPath $destDir)) {
        New-Item -ItemType Directory -Path $destDir -Force | Out-Null
    }

    Move-Item -LiteralPath $downloaded.FullName -Destination $DestinationPath -Force
    Write-SnLog -Level INFO -Message "Staging CSV saved to $DestinationPath"

    $rows = @(ConvertFrom-SnListDoCsv -Path $DestinationPath -Fields $Fields)
    Write-SnLog -Level INFO -Message "Parsed $($rows.Count) $Table rows from list.do CSV"
    return $rows
}
