#requires -Version 5.1
<#
.SYNOPSIS
  End-to-end test: Z-MediaStudio native MCP API + Z-AgentHub gateway binding.

.DESCRIPTION
  Starts real processes:
    1. zmediastudio.exe --mcp-http     (native Streamable HTTP MCP server on /mcp)
    2. zmediastudio.exe --mcp-stdio    (newline-delimited JSON-RPC over stdin/stdout)
    3. Z-AgentHub hub_server.py        (configured with sources.mcp_servers entry
                                        id=zmediastudio -> http://127.0.0.1:<port>/mcp)

  Verifies:
    * GET /health, Bearer token 401 (missing + wrong), initialize, notifications 202
    * tools/list = 13 mediakit_* tools
    * malformed JSON -> -32700, unknown tool -> isError true
    * tools/call: mediakit_ping, mediakit_generate_demo, mediakit_probe,
      mediakit_generate_demo(flac) + mediakit_transcode_audio -> mp3/mp4
    * stdio transport: 3 JSON-RPC responses on stdout
    * Z-AgentHub /api/health, /api/tools exposes mcp__zmediastudio__mediakit_*
    * Z-AgentHub /mcp initialize + tools/list + tools/call proxied to Z-MediaStudio

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File scripts\test-mcp-agenthub.ps1 -ExePath <zmediastudio.exe> -AgentHubDir <Z-AgentHub 目录>
#>
param(
    [string]$ExePath = '',
    [string]$AgentHubDir = '',
    [string]$PythonExe = '',
    [int]$PortBase = 0,
    [switch]$KeepWork
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
if ([string]::IsNullOrWhiteSpace($ExePath)) {
    $ExePath = Join-Path $RepoRoot 'bin\zmediastudio.exe'
}
if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) {
    throw ("missing zmediastudio.exe at {0}. Build it first (pmmake pmmake.pms --build --mode=Release)." -f $ExePath)
}
$ExePath = [System.IO.Path]::GetFullPath($ExePath)

function Resolve-Python {
    param([string]$Hint)
    $cands = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($Hint)) { $cands.Add($Hint) }
    if (-not [string]::IsNullOrWhiteSpace($env:Z_AGENTHUB_PYTHON)) { $cands.Add($env:Z_AGENTHUB_PYTHON) }
    $cmd = Get-Command python -ErrorAction SilentlyContinue
    if ($null -ne $cmd) { $cands.Add($cmd.Source) }
    $cmd3 = Get-Command python3 -ErrorAction SilentlyContinue
    if ($null -ne $cmd3) { $cands.Add($cmd3.Source) }
    if (-not [string]::IsNullOrWhiteSpace($env:SystemDrive)) {
        $cands.Add((Join-Path $env:SystemDrive 'Python314\python.exe'))
        $globs = @(Get-ChildItem -Path $env:SystemDrive -Directory -Filter 'Python3*' -ErrorAction SilentlyContinue)
        foreach ($g in $globs) { $cands.Add((Join-Path $g.FullName 'python.exe')) }
    }
    foreach ($c in $cands) {
        if (-not [string]::IsNullOrWhiteSpace($c) -and (Test-Path -LiteralPath $c -PathType Leaf)) { return $c }
    }
    throw 'python.exe not found. Pass -PythonExe <path-to-python.exe>.'
}

if ([string]::IsNullOrWhiteSpace($AgentHubDir)) {
    if (-not [string]::IsNullOrWhiteSpace($env:Z_AGENTHUB_DIR)) {
        $AgentHubDir = $env:Z_AGENTHUB_DIR
    }
    else {
        foreach ($guess in @(([string][char]71 + ':\Z-AgentHub'), (Join-Path (Split-Path -Parent $RepoRoot) 'Z-AgentHub'))) {
            if (Test-Path -LiteralPath (Join-Path $guess 'src\hub_server.py') -PathType Leaf) { $AgentHubDir = $guess; break }
        }
    }
}
if ([string]::IsNullOrWhiteSpace($AgentHubDir) -or -not (Test-Path -LiteralPath (Join-Path $AgentHubDir 'src\hub_server.py') -PathType Leaf)) {
    throw 'Z-AgentHub checkout not found. Pass -AgentHubDir <dir> or set Z_AGENTHUB_DIR.'
}
$AgentHubDir = [System.IO.Path]::GetFullPath($AgentHubDir)
$PythonExe = Resolve-Python $PythonExe

if ($PortBase -le 0) { $PortBase = 20000 + (($PID % 800) * 4) }
$McpPort = $PortBase
$HubPort = $PortBase + 1
$McpToken = 'zms-mcp-token-' + ($PID % 10000)
$HubToken = 'zms-hub-token-' + ($PID % 10000)

$WorkId = [Guid]::NewGuid().ToString('N').Substring(0, 8)
$Work = Join-Path ([System.IO.Path]::GetTempPath()) ('zmediastudio-mcp-test-' + $WorkId)
$HubWs = Join-Path $Work 'hub_ws'
New-Item -ItemType Directory -Force -Path $Work, $HubWs | Out-Null

$script:Pass = 0
$script:Fail = 0
$script:FailLines = New-Object System.Collections.Generic.List[string]

function Check {
    param([string]$Name, [bool]$Cond, [string]$Detail = '')
    if ($Cond) {
        $script:Pass++
        Write-Host ('PASS  ' + $Name)
    }
    else {
        $script:Fail++
        $line = $Name + $(if ($Detail) { '  [' + $Detail + ']' } else { '' })
        $script:FailLines.Add($line)
        Write-Host ('FAIL  ' + $line)
    }
}

function Read-SharedText {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { return '' }
    $share = [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete
    $fs = New-Object System.IO.FileStream($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, $share)
    try {
        $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8, $true)
        try { return $sr.ReadToEnd() } finally { $sr.Close() }
    }
    finally { $fs.Close() }
}

function Wait-FileMatch {
    param([string]$Path, [string]$Pattern, [int]$TimeoutSec = 20)
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        try {
            $txt = Read-SharedText $Path
            if ($txt -match $Pattern) { return $true }
        }
        catch { }
        Start-Sleep -Milliseconds 150
    }
    return $false
}

function Invoke-HttpJson {
    param(
        [string]$Method,
        [string]$Url,
        [string]$Token = '',
        [object]$Payload = $null,
        [string]$RawBody = '',
        [int]$TimeoutSec = 120
    )
    $req = [System.Net.HttpWebRequest]::Create($Url)
    $req.Method = $Method
    $req.KeepAlive = $false
    $req.Timeout = $TimeoutSec * 1000
    $req.ReadWriteTimeout = $TimeoutSec * 1000
    if (-not [string]::IsNullOrWhiteSpace($Token)) {
        $req.Headers.Add('Authorization', 'Bearer ' + $Token)
    }
    $bodyText = ''
    if ($null -ne $Payload) {
        $bodyText = ($Payload | ConvertTo-Json -Depth 30 -Compress)
    }
    elseif (-not [string]::IsNullOrWhiteSpace($RawBody)) {
        $bodyText = $RawBody
    }
    if ($Method -ne 'GET') {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($bodyText)
        $req.ContentType = 'application/json'
        $req.Accept = 'application/json, text/event-stream'
        $req.ContentLength = $bytes.Length
        $stream = $req.GetRequestStream()
        try { $stream.Write($bytes, 0, $bytes.Length) } finally { $stream.Close() }
    }
    $status = 0
    $respText = ''
    try {
        $resp = $req.GetResponse()
        try {
            $status = [int]$resp.StatusCode
            $reader = New-Object System.IO.StreamReader($resp.GetResponseStream(), [System.Text.Encoding]::UTF8)
            try { $respText = $reader.ReadToEnd() } finally { $reader.Close() }
        }
        finally { $resp.Close() }
    }
    catch [System.Net.WebException] {
        $webResp = $_.Exception.Response
        if ($null -eq $webResp) { throw }
        try {
            $status = [int]$webResp.StatusCode
            $reader = New-Object System.IO.StreamReader($webResp.GetResponseStream(), [System.Text.Encoding]::UTF8)
            try { $respText = $reader.ReadToEnd() } finally { $reader.Close() }
        }
        finally { $webResp.Close() }
    }
    $parsed = $null
    if (-not [string]::IsNullOrWhiteSpace($respText)) {
        try { $parsed = $respText | ConvertFrom-Json } catch { $parsed = $null }
    }
    return [pscustomobject]@{ Status = $status; Body = $respText; Json = $parsed }
}

function Mcp-Post {
    param([string]$Url, [string]$Token, [object]$Payload = $null, [string]$RawBody = '', [int]$TimeoutSec = 120)
    return Invoke-HttpJson -Method 'POST' -Url $Url -Token $Token -Payload $Payload -RawBody $RawBody -TimeoutSec $TimeoutSec
}

function Call-McpTool {
    param([string]$Url, [string]$Token, [string]$Name, [object]$Arguments, [int]$Id = 10, [int]$TimeoutSec = 120)
    $payload = @{
        jsonrpc = '2.0'
        id = $Id
        method = 'tools/call'
        params = @{ name = $Name; arguments = $Arguments }
    }
    return Mcp-Post -Url $Url -Token $Token -Payload $payload -TimeoutSec $TimeoutSec
}

function Compact-Text {
    param([string]$S)
    if ($null -eq $S) { return '' }
    return ($S -replace '\s+', '')
}

function Get-ToolText {
    param($Resp)
    if ($null -eq $Resp.Json -or $null -eq $Resp.Json.result) { return '' }
    $content = $Resp.Json.result.content
    if ($null -eq $content -or @($content).Count -eq 0) { return '' }
    return [string]$content[0].text
}

function Get-TextFromBody {
    param([string]$Body)
    return (Compact-Text $Body)
}

$mcpProc = $null
$hubProc = $null
$stdioProc = $null
$mcpOut = Join-Path $Work 'mcp.out'
$mcpErr = Join-Path $Work 'mcp.err'
$hubOut = Join-Path $Work 'hub.out'
$hubErr = Join-Path $Work 'hub.err'
$mcpUrl = 'http://127.0.0.1:' + $McpPort + '/mcp'
$healthUrl = 'http://127.0.0.1:' + $McpPort + '/health'
$hubBase = 'http://127.0.0.1:' + $HubPort
$hubMcp = $hubBase + '/mcp'

try {
    Write-Host ('work dir : ' + $Work)
    Write-Host ('exe      : ' + $ExePath)
    Write-Host ('agenthub : ' + $AgentHubDir)

    # 1) Z-MediaStudio native MCP HTTP server --------------------------------
    $mcpProc = Start-Process -FilePath $ExePath -PassThru -WindowStyle Hidden `
        -ArgumentList @('--mcp-http', ('--mcp-host=127.0.0.1'), ('--mcp-port=' + $McpPort), ('--mcp-token=' + $McpToken), '--run-ms=170000') `
        -RedirectStandardOutput $mcpOut -RedirectStandardError $mcpErr
    Check 'mcp server: ready line on stderr' (Wait-FileMatch $mcpErr '\[ready\] Z-MediaStudio MCP http=' 20) ('err=' + (Read-SharedText $mcpErr))

    $r = Invoke-HttpJson -Method 'GET' -Url $healthUrl
    Check 'mcp http: GET /health ok + tools=13' ($r.Status -eq 200 -and $r.Json.ok -eq $true -and $r.Json.tools -eq 13 -and $r.Json.service -eq 'zmediastudio-mcp') ('status=' + $r.Status)

    $initPayload = @{ jsonrpc = '2.0'; id = 1; method = 'initialize'; params = @{ protocolVersion = '2025-06-18'; capabilities = @{}; clientInfo = @{ name = 'zmediastudio-test'; version = '1.0' } } }
    $r = Mcp-Post -Url $mcpUrl -Token '' -Payload $initPayload
    Check 'mcp auth: missing token -> 401' ($r.Status -eq 401) ('status=' + $r.Status)

    $r = Mcp-Post -Url $mcpUrl -Token 'wrong-token' -Payload $initPayload
    Check 'mcp auth: wrong token -> 401' ($r.Status -eq 401) ('status=' + $r.Status)

    $r = Mcp-Post -Url $mcpUrl -Token $McpToken -Payload $initPayload
    Check 'mcp initialize: protocol 2025-06-18 + serverInfo zmediastudio-mcp' ($r.Status -eq 200 -and $r.Json.result.protocolVersion -eq '2025-06-18' -and $r.Json.result.serverInfo.name -eq 'zmediastudio-mcp') ('status=' + $r.Status)

    $r = Mcp-Post -Url $mcpUrl -Token $McpToken -Payload @{ jsonrpc = '2.0'; method = 'notifications/initialized'; params = @{} }
    Check 'mcp notifications/initialized -> 202 empty' ($r.Status -eq 202 -and $r.Body -eq '') ('status=' + $r.Status)

    $r = Mcp-Post -Url $mcpUrl -Token $McpToken -Payload @{ jsonrpc = '2.0'; id = 2; method = 'tools/list' }
    $toolNames = @()
    if ($null -ne $r.Json.result) { $toolNames = @($r.Json.result.tools | ForEach-Object { $_.name }) }
    $expected = @('mediakit_ping', 'mediakit_probe', 'mediakit_format_center', 'mediakit_mux_raw', 'mediakit_demux', 'mediakit_transcode_audio', 'mediakit_generate_demo', 'mediakit_transcode_video', 'mediakit_play_open', 'mediakit_play_control', 'mediakit_stream_push', 'mediakit_stream_pull', 'mediakit_stream_server')
    $missing = @($expected | Where-Object { $toolNames -notcontains $_ })
    Check 'mcp tools/list: thirteen mediakit_* tools' ($r.Status -eq 200 -and $missing.Count -eq 0 -and $toolNames.Count -eq 13) ('got=' + ($toolNames -join ','))

    $r = Mcp-Post -Url $mcpUrl -Token $McpToken -RawBody '{"jsonrpc": "2.0", "id": 3, "method": '
    Check 'mcp malformed JSON -> -32700' ($r.Status -eq 200 -and $r.Json.error.code -eq -32700) ('status=' + $r.Status + ' body=' + $r.Body)

    $r = Call-McpTool -Url $mcpUrl -Token $McpToken -Name 'mediakit_ping' -Arguments @{} -Id 4
    $txt = Compact-Text (Get-ToolText $r)
    Check 'tool mediakit_ping: isError=false + service banner' ($r.Status -eq 200 -and $r.Json.result.isError -eq $false -and $txt -match 'Z-MediaStudio' -and $txt -match 'engine=Z-MediaKit') ('text=' + $r.Body.Substring(0, [Math]::Min(180, $r.Body.Length)))

    $demoMp4 = Join-Path $Work 'hub_demo.mp4'
    $r = Call-McpTool -Url $mcpUrl -Token $McpToken -Name 'mediakit_generate_demo' -Arguments @{ output_path = $demoMp4; format = 'mp4'; frames = 12; width = 96; height = 64 } -Id 5
    Check 'tool mediakit_generate_demo: writes mp4' ($r.Status -eq 200 -and $r.Json.result.isError -eq $false -and (Test-Path -LiteralPath $demoMp4 -PathType Leaf) -and ((Get-Item -LiteralPath $demoMp4).Length -gt 1000)) ('text=' + (Get-ToolText $r))

    $r = Call-McpTool -Url $mcpUrl -Token $McpToken -Name 'mediakit_probe' -Arguments @{ path = $demoMp4 } -Id 6
    $txt = Compact-Text (Get-ToolText $r)
    Check 'tool mediakit_probe: tracks=2 + H.264 + AAC' ($r.Status -eq 200 -and $r.Json.result.isError -eq $false -and $txt -match 'tracks=2' -and $txt -match 'H\.264' -and $txt -match 'AAC') ('text=' + $r.Body.Substring(0, [Math]::Min(200, $r.Body.Length)))

    $flacIn = Join-Path $Work 'hub_tone.flac'
    $r = Call-McpTool -Url $mcpUrl -Token $McpToken -Name 'mediakit_generate_demo' -Arguments @{ output_path = $flacIn; format = 'flac'; video_codec = 'none'; audio_codec = 'flac'; frames = 10 } -Id 7
    Check 'tool mediakit_generate_demo: writes flac audio-only' ($r.Status -eq 200 -and $r.Json.result.isError -eq $false -and (Test-Path -LiteralPath $flacIn -PathType Leaf)) ('text=' + (Get-ToolText $r))

    $mp3Out = Join-Path $Work 'hub_tone.mp3.mp4'
    $r = Call-McpTool -Url $mcpUrl -Token $McpToken -Name 'mediakit_transcode_audio' -Arguments @{ input_path = $flacIn; output_path = $mp3Out; codec = 'mp3'; container = 'auto'; bitrate = 128 } -Id 8
    Check 'tool mediakit_transcode_audio: flac -> mp3/mp4' ($r.Status -eq 200 -and $r.Json.result.isError -eq $false -and (Test-Path -LiteralPath $mp3Out -PathType Leaf) -and ((Get-Item -LiteralPath $mp3Out).Length -gt 1000)) ('text=' + (Get-ToolText $r))

    $r = Call-McpTool -Url $mcpUrl -Token $McpToken -Name 'no_such_tool' -Arguments @{} -Id 9
    Check 'tool unknown: isError=true' ($r.Status -eq 200 -and $r.Json.result.isError -eq $true) ('text=' + $r.Body.Substring(0, [Math]::Min(120, $r.Body.Length)))

    # --- stdio transport ---------------------------------------------------
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $ExePath
    $psi.Arguments = '--mcp-stdio'
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $stdioProc = [System.Diagnostics.Process]::Start($psi)
    $stdioIn = @(
        '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"stdio-test","version":"1"}}}',
        '{"jsonrpc":"2.0","method":"notifications/initialized","params":{}}',
        '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}',
        '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"mediakit_ping","arguments":{}}}'
    )
    $stdinText = ($stdioIn -join "`n") + "`n"
    $stdinBytes = [System.Text.Encoding]::UTF8.GetBytes($stdinText)
    $stdinStream = $stdioProc.StandardInput.BaseStream
    $stdinStream.Write($stdinBytes, 0, $stdinBytes.Length)
    $stdinStream.Flush()
    $stdioProc.StandardInput.Close()
    $stdioOut = $stdioProc.StandardOutput.ReadToEnd()
    $stdioErr = $stdioProc.StandardError.ReadToEnd()
    $stdioProc.WaitForExit(20000) | Out-Null
    $stdioLines = @($stdioOut -split "`r?`n" | Where-Object { $_.Trim() -ne '' })
    $stdioOk = ($stdioLines.Count -eq 3)
    $stdioInit = $false
    $stdioTools = $false
    $stdioPing = $false
    foreach ($l in $stdioLines) {
        try {
            $o = $l | ConvertFrom-Json
            if ($o.id -eq 1 -and $o.result.serverInfo.name -eq 'zmediastudio-mcp') { $stdioInit = $true }
            if ($o.id -eq 2 -and @($o.result.tools).Count -eq 13) { $stdioTools = $true }
            if ($o.id -eq 3 -and $o.result.isError -eq $false) {
                $ptxt = Compact-Text ([string]$o.result.content[0].text)
                if ($ptxt -match 'Z-MediaStudio') { $stdioPing = $true }
            }
        }
        catch { }
    }
    Check 'stdio: 3 JSON-RPC responses on stdout only' ($stdioOk -and $stdioInit -and $stdioTools -and $stdioPing) ('lines=' + $stdioLines.Count + ' init=' + $stdioInit + ' tools=' + $stdioTools + ' ping=' + $stdioPing)

    # --- Z-AgentHub with Z-MediaStudio registered as mcp_servers ------------
    $hubCfgSrc = Join-Path $AgentHubDir 'z_agenthub.json'
    if (-not (Test-Path -LiteralPath $hubCfgSrc -PathType Leaf)) {
        $hubCfgSrc = Join-Path $AgentHubDir 'z_agenthub.example.json'
    }
    $hubCfg = [System.IO.File]::ReadAllText($hubCfgSrc, [System.Text.Encoding]::UTF8) | ConvertFrom-Json
    $hubCfg.workspace = $HubWs
    $hubCfg.deployment.host = '127.0.0.1'
    $hubCfg.deployment.port = $HubPort
    $hubCfg.deployment.auth = @{
        enabled = $true
        tokens = @(
            @{ token = $HubToken; user = 'admin'; role = 'admin'; tenant = 'default' }
        )
    }
    $hubCfg.context.memory_file = Join-Path $HubWs '.z_agenthub\memory.jsonl'
    $hubCfg.context.plan_file = Join-Path $HubWs '.z_agenthub\plan.json'
    $hubCfg.context.audit_file = Join-Path $HubWs '.z_agenthub\audit.jsonl'
    $hubCfg.evaluation.trace_file = Join-Path $HubWs '.z_agenthub\traces.jsonl'
    $hubCfg.evaluation.report_dir = Join-Path $HubWs '.z_agenthub\reports'
    if ($null -eq $hubCfg.sources) {
        $hubCfg | Add-Member -NotePropertyName sources -NotePropertyValue ([pscustomobject]@{})
    }
    $mcpServerCfg = @{
        id = 'zmediastudio'
        name = 'Z-MediaStudio'
        language = 'pascal'
        transport = 'http'
        url = $mcpUrl
        headers = @{ Authorization = ('Bearer ' + $McpToken) }
        risk = 'write'
        timeout_s = 90
    }
    $hubCfg.sources | Add-Member -NotePropertyName mcp_servers -NotePropertyValue @($mcpServerCfg) -Force
    $hubCfgPath = Join-Path $Work 'agenthub.zmediastudio.json'
    $hubJsonText = $hubCfg | ConvertTo-Json -Depth 40
    [System.IO.File]::WriteAllText($hubCfgPath, $hubJsonText, (New-Object System.Text.UTF8Encoding($false)))

    $hubScript = Join-Path $AgentHubDir 'src\hub_server.py'
    $hubProc = Start-Process -FilePath $PythonExe -PassThru -WindowStyle Hidden `
        -ArgumentList @('-X', 'utf8', $hubScript, '--config', $hubCfgPath, '--quiet') `
        -RedirectStandardOutput $hubOut -RedirectStandardError $hubErr -WorkingDirectory $AgentHubDir

    $hubUp = $false
    $hubDeadline = (Get-Date).AddSeconds(30)
    while ((Get-Date) -lt $hubDeadline) {
        try {
            $hr = Invoke-HttpJson -Method 'GET' -Url ($hubBase + '/api/health') -Token $HubToken -TimeoutSec 5
            if ($hr.Status -eq 200 -and $hr.Json.ok -eq $true) { $hubUp = $true; break }
        }
        catch { }
        Start-Sleep -Milliseconds 400
    }
    $hubErrTail = Read-SharedText $hubErr
    Check 'agenthub: hub HTTP server up with auth' ($hubUp) ('stderr=' + $hubErrTail.Substring(0, [Math]::Min(200, $hubErrTail.Length)))

    if ($hubUp) {
        $hr = Invoke-HttpJson -Method 'GET' -Url ($hubBase + '/api/tools') -Token $HubToken
        $apiTools = @()
        if ($null -ne $hr.Json -and $null -ne $hr.Json.tools) { $apiTools = @($hr.Json.tools | ForEach-Object { $_.name }) }
        $missingHub = @()
        foreach ($s in $expected) {
            $n = 'mcp__zmediastudio__' + $s
            if ($apiTools -notcontains $n) { $missingHub += $n }
        }
        Check 'agenthub /api/tools: registers thirteen mcp__zmediastudio__* tools' ($hr.Status -eq 200 -and $missingHub.Count -eq 0) ('missing=' + ($missingHub -join ','))

        $r = Mcp-Post -Url $hubMcp -Token $HubToken -Payload $initPayload
        if ($null -ne $r.Json -and $null -ne $r.Json.result) {
            # Hub answers may carry its own protocol version; only serverInfo name is asserted.
            $srvName = [string]$r.Json.result.serverInfo.name
            Check 'agenthub /mcp initialize: serverInfo z-agenthub' ($r.Status -eq 200 -and $srvName -match 'agenthub') ('status=' + $r.Status + ' name=' + $srvName)
        }
        else {
            Check 'agenthub /mcp initialize: serverInfo z-agenthub' $false ('status=' + $r.Status + ' body=' + $r.Body.Substring(0, [Math]::Min(160, $r.Body.Length)))
        }

        $r = Mcp-Post -Url $hubMcp -Token $HubToken -Payload @{ jsonrpc = '2.0'; id = 12; method = 'tools/list' }
        $hubToolNames = @()
        if ($null -ne $r.Json.result) { $hubToolNames = @($r.Json.result.tools | ForEach-Object { $_.name }) }
        $missingHub2 = @()
        foreach ($s in $expected) {
            $n = 'mcp__zmediastudio__' + $s
            if ($hubToolNames -notcontains $n) { $missingHub2 += $n }
        }
        Check 'agenthub /mcp tools/list: exposes Z-MediaStudio tools via Hub' ($r.Status -eq 200 -and $missingHub2.Count -eq 0) ('missing=' + ($missingHub2 -join ','))

        $r = Call-McpTool -Url $hubMcp -Token $HubToken -Name 'mcp__zmediastudio__mediakit_ping' -Arguments @{} -Id 13
        $ct = Get-TextFromBody $r.Body
        Check 'agenthub /mcp -> mediakit_ping returns engine banner' ($r.Status -eq 200 -and $r.Json.result.isError -eq $false -and $ct -match 'Z-MediaStudio' -and $ct -match 'engine=Z-MediaKit') ('body=' + $r.Body.Substring(0, [Math]::Min(260, $r.Body.Length)))

        $hubDemo = Join-Path $HubWs 'via_hub_demo.mp4'
        $r = Call-McpTool -Url $hubMcp -Token $HubToken -Name 'mcp__zmediastudio__mediakit_generate_demo' -Arguments @{ output_path = $hubDemo; format = 'mp4'; frames = 8; width = 64; height = 48 } -Id 14
        Check 'agenthub /mcp -> mediakit_generate_demo creates file' ($r.Status -eq 200 -and $r.Json.result.isError -eq $false -and (Test-Path -LiteralPath $hubDemo -PathType Leaf) -and ((Get-Item -LiteralPath $hubDemo).Length -gt 1000)) ('body=' + $r.Body.Substring(0, [Math]::Min(220, $r.Body.Length)))

        $r = Call-McpTool -Url $hubMcp -Token $HubToken -Name 'mcp__zmediastudio__mediakit_probe' -Arguments @{ path = $hubDemo } -Id 15
        $ct = Get-TextFromBody $r.Body
        Check 'agenthub /mcp -> mediakit_probe reports tracks=2' ($r.Status -eq 200 -and $r.Json.result.isError -eq $false -and $ct -match 'tracks=2') ('body=' + $r.Body.Substring(0, [Math]::Min(240, $r.Body.Length)))

        $hubFlac = Join-Path $HubWs 'via_hub_tone.flac'
        $hubMp3 = Join-Path $HubWs 'via_hub_tone_mp3.mp4'
        $r = Call-McpTool -Url $hubMcp -Token $HubToken -Name 'mcp__zmediastudio__mediakit_generate_demo' -Arguments @{ output_path = $hubFlac; format = 'flac'; video_codec = 'none'; audio_codec = 'flac'; frames = 8 } -Id 16
        $genOk = ($r.Status -eq 200 -and $r.Json.result.isError -eq $false -and (Test-Path -LiteralPath $hubFlac -PathType Leaf))
        $r = Call-McpTool -Url $hubMcp -Token $HubToken -Name 'mcp__zmediastudio__mediakit_transcode_audio' -Arguments @{ input_path = $hubFlac; output_path = $hubMp3; codec = 'mp3'; container = 'auto'; bitrate = 128 } -Id 17
        Check 'agenthub /mcp -> mediakit_transcode_audio flac -> mp3 via Hub' ($genOk -and $r.Status -eq 200 -and $r.Json.result.isError -eq $false -and (Test-Path -LiteralPath $hubMp3 -PathType Leaf) -and ((Get-Item -LiteralPath $hubMp3).Length -gt 1000)) ('genOk=' + $genOk + ' body=' + $r.Body.Substring(0, [Math]::Min(220, $r.Body.Length)))
    }
}
finally {
    foreach ($proc in @($stdioProc, $mcpProc, $hubProc)) {
        if ($null -ne $proc) {
            try {
                if (-not $proc.HasExited) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
            }
            catch { }
        }
    }
    $total = $script:Pass + $script:Fail
    Write-Host ''
    Write-Host ('RESULT  pass={0} fail={1} total={2}' -f $script:Pass, $script:Fail, $total)
    if ($script:Fail -eq 0) {
        Write-Host 'RESULT  zmediastudio mcp + agenthub: PASS'
    }
    else {
        Write-Host 'RESULT  zmediastudio mcp + agenthub: FAIL'
        foreach ($fl in $script:FailLines) { Write-Host ('  - ' + $fl) }
    }
    if ($KeepWork -or $script:Fail -gt 0) {
        Write-Host ('work dir kept: ' + $Work)
    }
    else {
        try { Remove-Item -LiteralPath $Work -Recurse -Force -ErrorAction SilentlyContinue } catch { }
    }
}
if ($script:Fail -gt 0) { exit 1 }
exit 0