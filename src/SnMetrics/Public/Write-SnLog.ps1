#Requires -Version 7.4
function Write-SnLog {
    <#
    .SYNOPSIS
        Writes a timestamped log line to the daily run log and optionally the console.

    .DESCRIPTION
        Appends to logs/run-yyyyMMdd.log under the repository root (or -LogDirectory).
        Levels DEBUG, INFO, WARN, and ERROR are supported. INFO and above are echoed
        to the console. Never pass credentials, tokens, or passwords in -Message.

    .PARAMETER Level
        Log severity. DEBUG is file-only; INFO and above also write to the console.

    .PARAMETER Message
        Message text (must not contain secrets).

    .PARAMETER LogDirectory
        Optional log folder. Defaults to <repo>/logs.

    .EXAMPLE
        Write-SnLog -Level INFO -Message 'Extract started'
    #>
    [CmdletBinding()]
    param(
        [Parameter()]
        [ValidateSet('DEBUG', 'INFO', 'WARN', 'ERROR')]
        [string]$Level = 'INFO',

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Message,

        [Parameter()]
        [string]$LogDirectory
    )

    if ([string]::IsNullOrWhiteSpace($LogDirectory)) {
        $LogDirectory = Join-Path $script:SnMetricsRepoRoot 'logs'
    }

    if (-not (Test-Path -LiteralPath $LogDirectory)) {
        New-Item -ItemType Directory -Path $LogDirectory -Force | Out-Null
    }

    $stamp = Get-Date -Format 'yyyyMMdd'
    $logPath = Join-Path $LogDirectory "run-$stamp.log"
    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "$timestamp [$Level] $Message"

    $utf8NoBom = [System.Text.UTF8Encoding]::new($false)
    [System.IO.File]::AppendAllText($logPath, $line + [Environment]::NewLine, $utf8NoBom)

    if ($Level -eq 'DEBUG') {
        return
    }

    switch ($Level) {
        'WARN'  { Write-Warning $Message }
        'ERROR' { Write-Host $line -ForegroundColor Red }
        default { Write-Host $line }
    }
}
