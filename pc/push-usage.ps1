# Claude on Garmin - sends the latest usage snapshot to the relay.
# Started in the background by statusline.ps1; can also be run by hand to test the relay.

$ErrorActionPreference = 'Stop'
$stateDir = Join-Path $env:LOCALAPPDATA 'ClaudeOnGarmin'
$logFile = Join-Path $stateDir 'push.log'

try {
    $config = Get-Content (Join-Path $PSScriptRoot 'config.json') -Raw | ConvertFrom-Json
    $body = Get-Content (Join-Path $stateDir 'usage.json') -Raw
    $sig = ''
    $sigFile = Join-Path $stateDir 'current.sig'
    if (Test-Path $sigFile) { $sig = (Get-Content $sigFile -Raw).Trim() }

    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $url = $config.relayUrl.TrimEnd('/') + '/v1/usage'
    Invoke-RestMethod -Uri $url -Method Put -Body $body -ContentType 'application/json' `
        -Headers @{ Authorization = 'Bearer ' + $config.writeToken } -TimeoutSec 10 | Out-Null

    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    $pushed = [ordered]@{ sig = $sig; at = $now } | ConvertTo-Json -Compress
    [System.IO.File]::WriteAllText((Join-Path $stateDir 'pushed.json'), $pushed, (New-Object System.Text.UTF8Encoding($false)))
    Set-Content -Path $logFile -Value ("{0} OK {1}" -f (Get-Date -Format s), $url) -Encoding utf8
} catch {
    try { Set-Content -Path $logFile -Value ("{0} FAILED {1}" -f (Get-Date -Format s), $_) -Encoding utf8 } catch { }
    exit 1
}
