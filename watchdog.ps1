$ErrorActionPreference = 'Continue'
$root = $PSScriptRoot
if (-not $root) { $root = Split-Path -Parent $MyInvocation.MyCommand.Path }
$logFile = Join-Path $root 'watchdog.log'
function Write-Log($msg) {
    try {
        $line = (Get-Date).ToString('o') + ' ' + $msg
        [System.IO.File]::AppendAllText($logFile, $line + "`r`n")
    } catch {}
}
$ok = $false
$client = New-Object System.Net.Sockets.TcpClient
try {
    $async = $client.BeginConnect('127.0.0.1', 8765, $null, $null)
    if ($async.AsyncWaitHandle.WaitOne(2000, $false) -and $client.Connected) { $ok = $true }
} catch {
    $ok = $false
} finally {
    try { $client.Close() } catch {}
}
if (-not $ok) {
    Write-Log 'port 8765 not responding, restarting iPad Dashboard Server task'
    try { Stop-ScheduledTask -TaskName 'iPad Dashboard Server' -ErrorAction SilentlyContinue } catch {}
    Start-Sleep -Seconds 2
    try {
        Start-ScheduledTask -TaskName 'iPad Dashboard Server'
        Write-Log 'restart issued'
    } catch {
        Write-Log ("restart failed: " + $_.Exception.Message)
    }
}
