# Claude on Garmin - statusLine script for Claude Code (Windows PowerShell 5.1+).
#
# Claude Code pipes session JSON to stdin. This script:
#   1. prints a one-line usage summary (shown in the Claude Code status line),
#   2. saves the latest rate-limit snapshot to %LOCALAPPDATA%\ClaudeOnGarmin\usage.json,
#   3. starts push-usage.ps1 in the background when the snapshot should go to the relay.
#
# It never blocks on the network, because Claude Code cancels slow status line scripts.

$ErrorActionPreference = 'Stop'

$MinAttemptGapSec = 60    # never try the relay more often than this
$HeartbeatSec     = 900   # re-push unchanged data this often so the watch knows it is fresh

function Get-UsageWindow($w) {
    if ($null -eq $w -or $null -eq $w.used_percentage) { return $null }
    $o = [ordered]@{ pct = [math]::Round([double]$w.used_percentage, 1) }
    if ($null -ne $w.resets_at) { $o.resets_at = [long]$w.resets_at }
    return $o
}

function Format-Remaining([long]$seconds) {
    if ($seconds -le 0) { return '0m' }
    $m = [math]::Floor($seconds / 60)
    if ($m -ge 1440) { return ('{0}d{1}h' -f [math]::Floor($m / 1440), [math]::Floor(($m % 1440) / 60)) }
    if ($m -ge 60)   { return ('{0}h{1:00}m' -f [math]::Floor($m / 60), ($m % 60)) }
    return ('{0}m' -f $m)
}

function Format-Window($label, $win, [long]$now) {
    if ($null -eq $win) { return $null }
    $text = '{0} {1}%' -f $label, [math]::Round($win.pct)
    if ($win.Contains('resets_at')) { $text += ' ({0})' -f (Format-Remaining ($win.resets_at - $now)) }
    return $text
}

$line = 'usage: n/a'
try {
    $reader = New-Object System.IO.StreamReader([Console]::OpenStandardInput(), [System.Text.Encoding]::UTF8)
    $raw = $reader.ReadToEnd()
    $session = $null
    if ($raw -and $raw.Trim()) { $session = $raw | ConvertFrom-Json }

    $fiveHour = $null
    $sevenDay = $null
    if ($null -ne $session -and $null -ne $session.rate_limits) {
        $fiveHour = Get-UsageWindow $session.rate_limits.five_hour
        $sevenDay = Get-UsageWindow $session.rate_limits.seven_day
    }

    if ($null -ne $fiveHour -or $null -ne $sevenDay) {
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()

        $parts = @()
        $p = Format-Window '5h' $fiveHour $now; if ($p) { $parts += $p }
        $p = Format-Window '7d' $sevenDay $now; if ($p) { $parts += $p }
        $line = $parts -join ' | '

        $payload = [ordered]@{ updated_at = $now }
        if ($null -ne $fiveHour) { $payload.five_hour = $fiveHour }
        if ($null -ne $sevenDay) { $payload.seven_day = $sevenDay }

        $stateDir = Join-Path $env:LOCALAPPDATA 'ClaudeOnGarmin'
        if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Force -Path $stateDir | Out-Null }
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText((Join-Path $stateDir 'usage.json'), ($payload | ConvertTo-Json -Compress -Depth 4), $utf8)

        # Signature uses whole percents, so the relay is only written when the number on the watch would change.
        $sig = '{0}|{1}|{2}|{3}' -f `
            $(if ($fiveHour) { [math]::Round($fiveHour.pct) }), $(if ($fiveHour) { $fiveHour.resets_at }), `
            $(if ($sevenDay) { [math]::Round($sevenDay.pct) }), $(if ($sevenDay) { $sevenDay.resets_at })
        [System.IO.File]::WriteAllText((Join-Path $stateDir 'current.sig'), $sig, $utf8)

        $pushedSig = ''
        $pushedAt = 0
        $pushedFile = Join-Path $stateDir 'pushed.json'
        if (Test-Path $pushedFile) {
            try {
                $pushed = Get-Content $pushedFile -Raw | ConvertFrom-Json
                $pushedSig = [string]$pushed.sig
                $pushedAt = [long]$pushed.at
            } catch { }
        }

        $attemptAt = 0
        $attemptFile = Join-Path $stateDir 'attempt.txt'
        if (Test-Path $attemptFile) { try { $attemptAt = [long](Get-Content $attemptFile -Raw).Trim() } catch { } }

        $changed = ($sig -ne $pushedSig)
        $stale = (($now - $pushedAt) -ge $HeartbeatSec)
        $configFile = Join-Path $PSScriptRoot 'config.json'
        if (($changed -or $stale) -and (($now - $attemptAt) -ge $MinAttemptGapSec) -and (Test-Path $configFile)) {
            [System.IO.File]::WriteAllText($attemptFile, [string]$now, $utf8)
            $pushScript = Join-Path $PSScriptRoot 'push-usage.ps1'
            Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
                '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"{0}"' -f $pushScript)
            ) | Out-Null
        }
    }

    # Diagnostics, written last so they can never delay the snapshot above. Local files only,
    # never pushed: rate_limits exactly as Claude Code sent it (to spot new windows such as a
    # per-model weekly limit), and the time this script last ran to the end.
    if ($null -ne $session -and $null -ne $session.rate_limits) {
        $diagDir = Join-Path $env:LOCALAPPDATA 'ClaudeOnGarmin'
        if (-not (Test-Path $diagDir)) { New-Item -ItemType Directory -Force -Path $diagDir | Out-Null }
        $diagEncoding = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText((Join-Path $diagDir 'rate-limits-raw.json'),
            ($session.rate_limits | ConvertTo-Json -Compress -Depth 8), $diagEncoding)
        [System.IO.File]::WriteAllText((Join-Path $diagDir 'last-complete-run.txt'), (Get-Date -Format s), $diagEncoding)
    }
} catch {
    $line = 'usage: error'
    try {
        $stateDir = Join-Path $env:LOCALAPPDATA 'ClaudeOnGarmin'
        if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Force -Path $stateDir | Out-Null }
        Set-Content -Path (Join-Path $stateDir 'statusline-error.log') -Value ("{0} {1}" -f (Get-Date -Format s), $_) -Encoding utf8
    } catch { }
}

[Console]::Out.Write($line)
