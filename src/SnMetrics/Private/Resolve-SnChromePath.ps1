#Requires -Version 7.4
function Resolve-SnChromePath {
    <#
    .SYNOPSIS
        Locates the Google Chrome executable on Windows.
    .DESCRIPTION
        Checks common install paths under Program Files and LocalAppData.
        Throws a clear error when Chrome is not found.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter()]
        [string]$ChromePath
    )

    if (-not [string]::IsNullOrWhiteSpace($ChromePath)) {
        if (-not (Test-Path -LiteralPath $ChromePath)) {
            throw "ChromePath does not exist: $ChromePath"
        }
        return (Resolve-Path -LiteralPath $ChromePath).Path
    }

    $candidates = @(
        (Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe')
        (Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe')
        (Join-Path $env:LOCALAPPDATA 'Google\Chrome\Application\chrome.exe')
    )

    foreach ($path in $candidates) {
        if (-not [string]::IsNullOrWhiteSpace($path) -and (Test-Path -LiteralPath $path)) {
            return (Resolve-Path -LiteralPath $path).Path
        }
    }

    throw 'Google Chrome was not found. Install Chrome or pass -ChromePath to Connect-SnBrowserSession.'
}

function Get-SnFreeTcpPort {
    <#
    .SYNOPSIS
        Returns an unused local TCP port for Chrome remote debugging.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param()

    $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
    try {
        $listener.Start()
        return ([System.Net.IPEndPoint]$listener.LocalEndpoint).Port
    }
    finally {
        $listener.Stop()
    }
}
