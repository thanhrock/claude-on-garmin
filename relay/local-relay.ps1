# Claude on Garmin - local relay for development (same API as relay/worker.js).
# Listens on http://localhost:<Port>/ only, so it is reachable from this PC (and the
# Connect IQ simulator) but not from a real watch. Stop it with Ctrl+C.
#
#   PUT /v1/usage   Authorization: Bearer <writeToken>   body: usage JSON
#   GET /v1/usage   Authorization: Bearer <readToken>

param(
    [int]$Port = 8787,
    [string]$ConfigPath = (Join-Path $PSScriptRoot '..\pc\config.json')
)

$ErrorActionPreference = 'Stop'
$config = Get-Content $ConfigPath -Raw | ConvertFrom-Json
$dataFile = Join-Path $PSScriptRoot 'local-relay-data.json'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Send-Json($response, [int]$status, [string]$json) {
    $bytes = $utf8.GetBytes($json)
    $response.StatusCode = $status
    $response.ContentType = 'application/json'
    $response.Headers['Cache-Control'] = 'no-store'
    $response.ContentLength64 = $bytes.Length
    $response.OutputStream.Write($bytes, 0, $bytes.Length)
    $response.OutputStream.Close()
}

function Get-Bearer($request) {
    $auth = $request.Headers['Authorization']
    if ($auth -and $auth.StartsWith('Bearer ')) { return $auth.Substring(7) }
    return ''
}

$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-Host "Local relay listening on http://localhost:$Port/ (Ctrl+C to stop)"

try {
    while ($listener.IsListening) {
        $task = $listener.GetContextAsync()
        while (-not $task.AsyncWaitHandle.WaitOne(250)) { }
        $ctx = $task.Result
        $req = $ctx.Request
        $res = $ctx.Response
        try {
            $token = Get-Bearer $req
            if ($req.Url.AbsolutePath -ne '/v1/usage') {
                Send-Json $res 404 '{"error":"not_found"}'
            } elseif ($req.HttpMethod -eq 'PUT') {
                if (-not $config.writeToken -or $token -cne $config.writeToken) {
                    Send-Json $res 401 '{"error":"unauthorized"}'
                } else {
                    $body = (New-Object System.IO.StreamReader($req.InputStream, $utf8)).ReadToEnd()
                    $null = $body | ConvertFrom-Json   # reject anything that is not JSON
                    [System.IO.File]::WriteAllText($dataFile, $body, $utf8)
                    Send-Json $res 200 '{"ok":true}'
                }
            } elseif ($req.HttpMethod -eq 'GET') {
                if (-not $config.readToken -or $token -cne $config.readToken) {
                    Send-Json $res 401 '{"error":"unauthorized"}'
                } elseif (-not (Test-Path $dataFile)) {
                    Send-Json $res 404 '{"error":"no_data"}'
                } else {
                    Send-Json $res 200 ([System.IO.File]::ReadAllText($dataFile))
                }
            } else {
                Send-Json $res 405 '{"error":"method_not_allowed"}'
            }
            Write-Host ("{0} {1} {2} -> {3}" -f (Get-Date -Format T), $req.HttpMethod, $req.Url.AbsolutePath, $res.StatusCode)
        } catch {
            try { Send-Json $res 400 '{"error":"bad_request"}' } catch { }
        }
    }
} finally {
    $listener.Stop()
}
