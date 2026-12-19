#Requires -Version 7.4
function Invoke-SnCdpCommand {
    <#
    .SYNOPSIS
        Sends one Chrome DevTools Protocol command over a WebSocket and returns the result.
    .DESCRIPTION
        Used to read cookies from a Chrome instance started with --remote-debugging-port.
        Never logs cookie values or other sensitive CDP payloads.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject])]
    param(
        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$WebSocketUrl,

        [Parameter(Mandatory)]
        [ValidateNotNullOrEmpty()]
        [string]$Method,

        [Parameter()]
        [hashtable]$Params = @{},

        [Parameter()]
        [ValidateRange(1, 120)]
        [int]$TimeoutSec = 30
    )

    $ws = [System.Net.WebSockets.ClientWebSocket]::new()
    $cts = [System.Threading.CancellationTokenSource]::new([TimeSpan]::FromSeconds($TimeoutSec))
    try {
        $connectTask = $ws.ConnectAsync([Uri]$WebSocketUrl, $cts.Token)
        $null = $connectTask.GetAwaiter().GetResult()

        $script:SnCdpCommandId++
        $commandId = [int]$script:SnCdpCommandId
        if ($commandId -le 0) {
            $script:SnCdpCommandId = 1
            $commandId = 1
        }

        $payload = @{
            id     = $commandId
            method = $Method
            params = $Params
        } | ConvertTo-Json -Compress -Depth 8

        $sendBytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
        $sendSegment = [ArraySegment[byte]]::new($sendBytes)
        $null = $ws.SendAsync(
            $sendSegment,
            [System.Net.WebSockets.WebSocketMessageType]::Text,
            $true,
            $cts.Token
        ).GetAwaiter().GetResult()

        $deadline = [datetime]::UtcNow.AddSeconds($TimeoutSec)
        while ([datetime]::UtcNow -lt $deadline) {
            $message = Receive-SnCdpMessage -WebSocket $ws -CancellationToken $cts.Token
            if ([string]::IsNullOrWhiteSpace($message)) {
                continue
            }

            $parsed = $message | ConvertFrom-Json
            if ($null -eq $parsed.id -or [int]$parsed.id -ne $commandId) {
                continue
            }

            if ($null -ne $parsed.PSObject.Properties['error'] -and $null -ne $parsed.error) {
                $errMsg = [string]$parsed.error.message
                if ([string]::IsNullOrWhiteSpace($errMsg)) {
                    $errMsg = 'CDP command failed.'
                }
                throw "Chrome DevTools Protocol error for ${Method}: $errMsg"
            }

            return $parsed.result
        }

        throw "Timed out waiting for Chrome DevTools Protocol response to $Method."
    }
    finally {
        if ($ws.State -eq [System.Net.WebSockets.WebSocketState]::Open) {
            try {
                $ws.CloseAsync(
                    [System.Net.WebSockets.WebSocketCloseStatus]::NormalClosure,
                    'done',
                    [System.Threading.CancellationToken]::None
                ).GetAwaiter().GetResult() | Out-Null
            }
            catch {
                # Ignore close failures during cleanup.
            }
        }
        $ws.Dispose()
        $cts.Dispose()
    }
}

function Receive-SnCdpMessage {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [System.Net.WebSockets.ClientWebSocket]$WebSocket,

        [Parameter(Mandatory)]
        [System.Threading.CancellationToken]$CancellationToken
    )

    $buffer = [byte[]]::new(65536)
    $segments = [System.Collections.Generic.List[byte]]::new()

    while ($true) {
        $segment = [ArraySegment[byte]]::new($buffer)
        $result = $WebSocket.ReceiveAsync($segment, $CancellationToken).GetAwaiter().GetResult()
        if ($result.MessageType -eq [System.Net.WebSockets.WebSocketMessageType]::Close) {
            return $null
        }

        if ($result.Count -gt 0) {
            $segments.AddRange([byte[]]@($buffer[0..($result.Count - 1)]))
        }

        if ($result.EndOfMessage) {
            break
        }
    }

    if ($segments.Count -eq 0) {
        return $null
    }

    return [System.Text.Encoding]::UTF8.GetString($segments.ToArray())
}
