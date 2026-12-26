#requires -Version 5.1
<#
.SYNOPSIS
  Real-agent demo: a local LLM drives Z-AgentHub, which discovers and calls the
  Z-MediaStudio native MCP tools (mcp__zmediastudio__mediakit_*).

.DESCRIPTION
  1. Starts zmediastudio.exe --mcp-http on a local port with a Bearer token.
  2. Builds a temporary Z-AgentHub config (agent.provider=local, agent.model=<model>,
     sources.mcp_servers=[zmediastudio]) and starts hub_server.py with
     Z_AGENTHUB_BACKEND_URL pointing at an OpenAI-compatible model endpoint.
  3. Sends POST /api/chat (wait=true) with a prompt asking the agent to generate a
     demo clip and probe it with the Z-MediaStudio tools.
  4. Writes the raw task JSON (answer, steps, tool_calls) to -RawOut.

  The model must support tool calling. On a machine with the Z-AgentHub GPU stack the
  relay serves local/qwen3-4b-instruct-2507 at http://127.0.0.1:19100/v1.
#>
param(
  [string]$ExePath = '',
  [string]$AgentHubDir = '',
  [string]$BackendUrl = 'http://127.0.0.1:19100/v1',
  [string]$Model = 'local/qwen3-4b-instruct-2507',
  [int]$McpPort = 19951,
  [int]$HubPort = 19351,
  [string]$RawOut = '',
  [string]$Prompt = ''
)
$ErrorActionPreference = 'Stop'
if ([string]::IsNullOrWhiteSpace($ExePath)) { $ExePath = Join-Path (Split-Path $PSScriptRoot -Parent) 'bin\zmediastudio.exe' }
if ([string]::IsNullOrWhiteSpace($AgentHubDir)) {
  $guess = ([string][char]71) + ':\Z-AgentHub'
  if (Test-Path -LiteralPath (Join-Path $guess 'src\hub_server.py') -PathType Leaf) { $AgentHubDir = $guess }
}
if ([string]::IsNullOrWhiteSpace($AgentHubDir) -or -not (Test-Path -LiteralPath (Join-Path $AgentHubDir 'src\hub_server.py') -PathType Leaf)) {
  throw 'Z-AgentHub directory not found; pass -AgentHubDir <dir containing src\hub_server.py>.'
}
if (-not (Test-Path -LiteralPath $ExePath -PathType Leaf)) { throw ('zmediastudio.exe not found: ' + $ExePath) }
if ([string]::IsNullOrWhiteSpace($RawOut)) { $RawOut = Join-Path $env:TEMP 'zms_agent_call_raw.json' }
if ([string]::IsNullOrWhiteSpace($Prompt)) {
  $Prompt = '请调用 Z-MediaStudio 提供的工具完成：1) 在当前工作区生成一个 64x48、8 帧的 MP4 演示样片，文件名 agent_demo.mp4；2) 探测 agent_demo.mp4 并告诉我轨道数；3) 把结果用一句话汇报。'
}

$work = Join-Path $env:TEMP ('zms_agent_demo_' + [DateTime]::Now.ToString('yyyyMMdd_HHmmss'))
$ws = Join-Path $work 'workspace'
New-Item -ItemType Directory -Force $ws | Out-Null
$mcpToken = 'zms-agent-demo-token'
$hubToken = 'hub-agent-demo-token'
$mcpUrl = "http://127.0.0.1:$McpPort/mcp"
$mcpBase = "http://127.0.0.1:$McpPort"
$hubBase = "http://127.0.0.1:$HubPort"

$py = 'python'
$py314 = Join-Path (([string][char]67) + ':' + [string][char]92) 'Python314\python.exe'
if (Test-Path -LiteralPath $py314 -PathType Leaf) { $py = $py314 }

$mcpProc = Start-Process -FilePath $ExePath -ArgumentList @('--mcp-http', '--mcp-host=127.0.0.1', "--mcp-port=$McpPort", "--mcp-token=$mcpToken") -WorkingDirectory $work -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $work 'mcp.out') -RedirectStandardError (Join-Path $work 'mcp.err')
$hubProc = $null
try {
  $ok = $false
  for ($i = 0; $i -lt 50; $i++) {
    try { $h = Invoke-RestMethod -Uri "$mcpBase/health" -TimeoutSec 2; if ($h.ok -eq $true) { $ok = $true; break } } catch { }
    Start-Sleep -Milliseconds 200
  }
  if (-not $ok) { throw 'zmediastudio MCP endpoint did not come up' }

  $cfgSrc = Join-Path $AgentHubDir 'z_agenthub.json'
  if (-not (Test-Path -LiteralPath $cfgSrc -PathType Leaf)) { $cfgSrc = Join-Path $AgentHubDir 'z_agenthub.example.json' }
  $cfg = [IO.File]::ReadAllText($cfgSrc, [Text.Encoding]::UTF8) | ConvertFrom-Json
  $cfg.workspace = $ws
  $cfg.deployment.host = '127.0.0.1'
  $cfg.deployment.port = $HubPort
  $cfg.deployment.auth = @{ enabled = $true; tokens = @(@{ token = $hubToken; user = 'admin'; role = 'admin'; tenant = 'default' }) }
  $cfg.agent.provider = 'local'
  $cfg.agent.model = $Model
  $cfg.agent.max_steps = 8
  $cfg.agent.max_tool_calls = 12
  $cfg.agent.enable_tools = $true
  $cfg.context.memory_file = Join-Path $ws '.z_agenthub\memory.jsonl'
  $cfg.context.plan_file = Join-Path $ws '.z_agenthub\plan.json'
  $cfg.context.audit_file = Join-Path $ws '.z_agenthub\audit.jsonl'
  $cfg.evaluation.trace_file = Join-Path $ws '.z_agenthub\traces.jsonl'
  $cfg.evaluation.report_dir = Join-Path $ws '.z_agenthub\reports'
  if ($null -eq $cfg.sources) { $cfg | Add-Member -NotePropertyName sources -NotePropertyValue ([pscustomobject]@{}) }
  $mcpEntry = @{ id = 'zmediastudio'; name = 'Z-MediaStudio'; language = 'pascal'; transport = 'http'; url = $mcpUrl; headers = @{ Authorization = ('Bearer ' + $mcpToken) }; risk = 'write'; timeout_s = 90 }
  $cfg.sources | Add-Member -NotePropertyName mcp_servers -NotePropertyValue @($mcpEntry) -Force
  $cfgPath = Join-Path $work 'agenthub.zmediastudio.json'
  [IO.File]::WriteAllText($cfgPath, ($cfg | ConvertTo-Json -Depth 40), (New-Object Text.UTF8Encoding($false)))

  $env:Z_AGENTHUB_BACKEND_URL = $BackendUrl
  $hubScript = Join-Path $AgentHubDir 'src\hub_server.py'
  $hubProc = Start-Process -FilePath $py -ArgumentList @('-X', 'utf8', $hubScript, '--config', $cfgPath, '--quiet') -WorkingDirectory $AgentHubDir -PassThru -WindowStyle Hidden -RedirectStandardOutput (Join-Path $work 'hub.out') -RedirectStandardError (Join-Path $work 'hub.err')
  $ok = $false
  for ($i = 0; $i -lt 100; $i++) {
    try { $hr = Invoke-RestMethod -Uri "$hubBase/api/health" -Headers @{ Authorization = "Bearer $hubToken" } -TimeoutSec 3; if ($hr.ok -eq $true) { $ok = $true; break } } catch { }
    Start-Sleep -Milliseconds 300
  }
  if (-not $ok) { $e = Get-Content (Join-Path $work 'hub.err') -Raw -ErrorAction SilentlyContinue; throw "hub did not come up: $e" }

  $tools = Invoke-RestMethod -Uri "$hubBase/api/tools" -Headers @{ Authorization = "Bearer $hubToken" } -TimeoutSec 10
  $zmsTools = @($tools.tools | Where-Object { $_.name -like 'mcp__zmediastudio__*' } | ForEach-Object { $_.name })
  Write-Host ('hub tools (' + $zmsTools.Count + '): ' + ($zmsTools -join ', '))

  $body = @{ message = $Prompt; wait = $true } | ConvertTo-Json -Depth 5
  $resp = Invoke-RestMethod -Method Post -Uri "$hubBase/api/chat" -Headers @{ Authorization = "Bearer $hubToken" } -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) -TimeoutSec 300
  [IO.File]::WriteAllText($RawOut, ($resp | ConvertTo-Json -Depth 40), (New-Object Text.UTF8Encoding($false)))
  $t = $resp.task
  Write-Host ('task status: ' + $t.status + ' id=' + $t.id)
  Write-Host ('model: ' + $t.result.model + ' provider=' + $t.result.provider + ' steps=' + $t.result.steps)
  foreach ($tc in @($t.result.tool_calls)) { Write-Host ('  step ' + $tc.step + ': ' + $tc.name + ' ok=' + $tc.ok) }
  Write-Host ('answer: ' + $t.result.answer)
  Write-Host ('raw: ' + $RawOut)
  $demo = Get-ChildItem -LiteralPath $work -Recurse -Filter 'agent_demo.mp4' -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($null -ne $demo) { Write-Host ('agent_demo.mp4 bytes=' + $demo.Length) }
  $bodyText = [IO.File]::ReadAllText($RawOut, [Text.Encoding]::UTF8)
  if ($t.status -ne 'succeeded' -or $bodyText -notmatch 'mcp__zmediastudio__mediakit_generate_demo' -or $bodyText -notmatch 'mcp__zmediastudio__mediakit_probe') {
    throw 'agent call did not succeed with the expected Z-MediaStudio tool calls'
  }
} finally {
  foreach ($p in @($hubProc, $mcpProc)) { if ($null -ne $p) { try { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue } } catch { } } }
}