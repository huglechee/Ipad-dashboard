$ErrorActionPreference = 'SilentlyContinue'
$port = 8765
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://+:$port/")
$listener.Start()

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

while ($listener.IsListening) {
    try {
        $ctx = $listener.GetContext()
        $path = $ctx.Request.Url.AbsolutePath
        if ($path -eq '/doorbell') {
            # Trigger (GET or POST): Scrypted automation calls this on doorbell press.
            $now = Get-Date
            $triggerFile = Join-Path $PSScriptRoot 'doorbell-trigger.txt'
            [System.IO.File]::WriteAllText($triggerFile, $now.ToString('o'))
            Send-Json $ctx ('{"ok":true,"at":"' + $now.ToString('o') + '"}')
        } elseif ($path -eq '/doorbell-state') {
            $active = $false
            $at = ''
            $triggerFile = Join-Path $PSScriptRoot 'doorbell-trigger.txt'
            if (Test-Path $triggerFile) {
                $stamp = (Get-Item $triggerFile).LastWriteTime
                $at = $stamp.ToString('o')
                if (((Get-Date) - $stamp).TotalSeconds -le 60) { $active = $true }
            }
            Send-Json $ctx ('{"active":' + $active.ToString().ToLower() + ',"at":"' + $at + '"}')
        } elseif ($path -eq '/doorbell-snapshot') {
            $snap = Join-Path $PSScriptRoot 'doorbell-snapshot.jpg'
            if (Test-Path $snap) {
                Send-Bytes $ctx ([System.IO.File]::ReadAllBytes($snap)) 'image/jpeg'
            } else {
                $ctx.Response.StatusCode = 404
                $ctx.Response.OutputStream.Close()
            }
        } else {
            if ($path -eq '/homeview' -or $path -eq '/homeview.html') {
                $file = Join-Path $PSScriptRoot 'homeview.html'
            } elseif ($path -eq '/echo' -or $path -eq '/echo.html') {
                $file = Join-Path $PSScriptRoot 'echo.html'
            } else {
                $file = Join-Path $PSScriptRoot 'index.html'
            }
            $bytes = [System.IO.File]::ReadAllBytes($file)
            Send-Bytes $ctx $bytes 'text/html; charset=utf-8'
        }
    } catch {
        Start-Sleep -Seconds 1
    }
}
