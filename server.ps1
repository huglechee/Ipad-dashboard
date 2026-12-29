$ErrorActionPreference = 'Continue'
$port = 8765
$root = $PSScriptRoot
if (-not $root) { $root = Split-Path -Parent $MyInvocation.MyCommand.Path }
$logFile = Join-Path $root 'server.log'

function Write-Log($msg) {
    try {
        $line = (Get-Date).ToString('o') + ' ' + $msg
        [System.IO.File]::AppendAllText($logFile, $line + "`r`n")
    } catch {}
}
function Send-Bytes($ctx, $bytes, $contentType) {
    $ctx.Response.ContentType = $contentType
    $ctx.Response.Headers.Add('Cache-Control', 'no-store')
    $ctx.Response.ContentLength64 = $bytes.Length
    $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $ctx.Response.OutputStream.Close()
}
function Send-Json($ctx, $json) {
    Send-Bytes $ctx ([System.Text.Encoding]::UTF8.GetBytes($json)) 'application/json; charset=utf-8'
}

Write-Log 'server starting'
while ($true) {
    $listener = $null
    try {
        $listener = New-Object System.Net.HttpListener
        $listener.Prefixes.Add("http://+:$port/")
        $listener.Start()
        Write-Log "listening on port $port"
        while ($listener.IsListening) {
            $ctx = $null
            try {
                $ctx = $listener.GetContext()
            } catch {
                Write-Log ("GetContext failed: " + $_.Exception.Message)
                break
            }
            try {
                $path = $ctx.Request.Url.AbsolutePath
                if ($path -eq '/doorbell') {
                    # Trigger (GET or POST): Scrypted automation calls this on doorbell press.
                    $now = Get-Date
                    $triggerFile = Join-Path $root 'doorbell-trigger.txt'
                    [System.IO.File]::WriteAllText($triggerFile, $now.ToString('o'))
                    Send-Json $ctx ('{"ok":true,"at":"' + $now.ToString('o') + '"}')
                } elseif ($path -eq '/doorbell-state') {
                    $active = $false
                    $at = ''
                    $triggerFile = Join-Path $root 'doorbell-trigger.txt'
                    if (Test-Path $triggerFile) {
                        $stamp = (Get-Item $triggerFile).LastWriteTime
                        $at = $stamp.ToString('o')
                        if (((Get-Date) - $stamp).TotalSeconds -le 60) { $active = $true }
                    }
                    Send-Json $ctx ('{"active":' + $active.ToString().ToLower() + ',"at":"' + $at + '"}')
                } elseif ($path -eq '/doorbell-snapshot') {
                    $snap = Join-Path $root 'doorbell-snapshot.jpg'
                    if (Test-Path $snap) {
                        Send-Bytes $ctx ([System.IO.File]::ReadAllBytes($snap)) 'image/jpeg'
                    } else {
                        $ctx.Response.StatusCode = 404
                        $ctx.Response.OutputStream.Close()
                    }
                } else {
                    if ($path -eq '/homeview' -or $path -eq '/homeview.html') {
                        $file = Join-Path $root 'homeview.html'
                    } elseif ($path -eq '/echo' -or $path -eq '/echo.html') {
                        $file = Join-Path $root 'echo.html'
                    } else {
                        $file = Join-Path $root 'index.html'
                    }
                    $bytes = [System.IO.File]::ReadAllBytes($file)
                    Send-Bytes $ctx $bytes 'text/html; charset=utf-8'
                }
            } catch {
                Write-Log ("request failed: " + $_.Exception.Message)
                try { $ctx.Response.StatusCode = 500 } catch {}
                try { $ctx.Response.OutputStream.Close() } catch {}
                try { $ctx.Response.Close() } catch {}
            }
        }
        Write-Log 'listener stopped, recreating'
    } catch {
        Write-Log ("listener failed: " + $_.Exception.Message)
    } finally {
        if ($listener) {
            try { $listener.Stop() } catch {}
            try { $listener.Close() } catch {}
        }
    }
    Start-Sleep -Seconds 2
}
