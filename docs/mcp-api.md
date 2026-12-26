# Z-MediaStudio 原生 MCP API 参考

- 服务名：`zmediastudio-mcp` · 标题：`Z-MediaStudio` · 版本：`1.0.0`
- 协议版本：MCP `2025-06-18`（initialize 时回显该版本）
- 传输：Streamable HTTP（`POST /mcp`）+ stdio（`--mcp-stdio`）
- 默认监听：`127.0.0.1:19931`（GUI 第 ④ 页）/ `127.0.0.1:19921`（`--mcp-http`）；可用 `--mcp-host`、`--mcp-port`、`--mcp-token` 修改
- 鉴权：`Authorization: Bearer <token>`，或 `Authorization: <token>` 原始值相等；缺失或错误返回 HTTP 401

## 1. HTTP 路由

| 方法 | 路径 | 说明 | 响应 |
|------|------|------|------|
| POST | `/mcp` | JSON-RPC 2.0（单条或批量） | 200 + JSON；通知 202 空体 |
| GET | `/health` `/healthz` | 健康检查（免 token） | 200 + JSON（见 1.1） |
| OPTIONS | 任意 | CORS 预检 | 204 |
| 其它路径 | — | — | 404 `not_found` JSON |
| 非 POST 到 `/mcp` | — | — | 405 `method_not_allowed` JSON |

`GET /mcp` 与 `/` 均按 `/mcp` 处理。

### 1.1 `/health` 响应字段

```json
{"ok":true,"service":"zmediastudio-mcp","title":"Z-MediaStudio","version":"1.0.0","transport":"streamable-http","tools":7,"requests":12,"uptime_note":"hosted by Z-MediaStudio LCL app / CLI"}
```

### 1.2 状态码细则

- 请求体为空：HTTP 400，body 为 JSON-RPC `-32700`（message「空请求体」）。
- 请求体非空但不是合法 JSON：HTTP 200，body 为 JSON-RPC `-32700`（Parse error）。
- 404 / 405 返回普通 JSON：`{"ok":false,"error":"not_found","message":"..."}` 或 `method_not_allowed`。

## 2. JSON-RPC 方法

| 方法 | 说明 | 结果 |
|------|------|------|
| `initialize` | 握手 | 协议 / capabilities / serverInfo，见 2.1 |
| `notifications/*` | 通知 | HTTP 202 空体，无 JSON-RPC 响应 |
| `ping` | 探活 | `{}` |
| `tools/list` | 列出 7 个工具 | `{ tools: [ ... ] }`，见 2.2 |
| `tools/call` | 调用工具 | 见 2.3（content/isError 等） |
| `resources/list` | 空列表 | `{ resources: [] }` |
| `prompts/list` | 空列表 | `{ prompts: [] }` |
| `logging/setLevel` | 接受并忽略 | `{}` |

### 2.1 `initialize` 结果

```json
{"protocolVersion":"2025-06-18","capabilities":{"tools":{}},"serverInfo":{"name":"zmediastudio-mcp","title":"Z-MediaStudio","version":"1.0.0"}}
```

### 2.2 `tools/list` 结果

每个工具含 `name`、`title`、`description`、`inputSchema`（JSON Schema，`type: object`）。

### 2.3 `tools/call` 结果

```json
{"content":[{"type":"text","text":"<结果文本>"}],"isError":false,"structuredContent":{"ok":true,"tool":"<工具名>","summary":"<摘要>"}}
```

`mediakit_ping` 的 `structuredContent` 额外带 `tools: 7`。

错误码：`-32700` 解析失败 / 空请求体；`-32601` 方法不存在；`-32602` 参数错误（如 `tools/call` 缺 name）；未知工具返回正常结果但 `isError: true`。

## 3. 工具一览（7 个）

| 工具 | 标题 | 参数（必填加 *） |
|------|------|------------------|
| `mediakit_ping` | 服务探活 | 无 |
| `mediakit_probe` | 媒体探测 | `path`* |
| `mediakit_format_center` | 格式与能力矩阵 | `filter`（可选） |
| `mediakit_mux_raw` | 裸流封装 | `output_path`*、`video_path`、`audio_path` 等 |
| `mediakit_demux` | 容器解封装 | `input_path`*、`video_output`、`audio_output` |
| `mediakit_transcode_audio` | 音频转码 | `input_path`*、`output_path`*、`codec`* 等 |
| `mediakit_generate_demo` | 生成演示素材 | `output_path`*、`format`、`video_codec` 等 |

参数枚举与默认值（以 `inputSchema` 为准）：

- `mediakit_format_center.filter`：可选关键字，如 `mp4` / `aac` / `opus`，省略返回全部 11 个档案。
- `mediakit_mux_raw`：`video_path` 与 `audio_path` 至少给一项；`format` 取 `mp4` / `mkv` / `flac`（默认 `mp4`）；`fps_num`=30、`fps_den`=1；`audio_codec` 取 `auto` / `mp3` / `aac` / `flac` / `opus`（默认 `auto`）。
- `mediakit_demux`：`video_output` 与 `audio_output` 至少给一项。
- `mediakit_transcode_audio`：`codec` 取 `mp3` / `aac` / `flac` / `opus`；`container` 取 `auto` / `mp4` / `mkv` / `flac`（`auto`：FLAC→flac、Opus→mkv、其余→mp4）；`sample_rate`、`channels`、`bitrate_kbps` 省略或 0 表示保持源/默认。
- `mediakit_generate_demo`：`format` 取 `mp4` / `mkv` / `flac`（默认 `mp4`）；`video_codec` 取 `h264` / `h265` / `none`（默认 `h264`）；`audio_codec` 取 `mp3` / `aac` / `flac` / `opus` / `none`（默认 `aac`）；`width`=160、`height`=120、`frames`=30、`fps`=30、`qparam`=28。

注意参数名是 `video_codec` / `audio_codec`（不是 vcodec / acodec）；生成纯 FLAC 音频样片：`format="flac"`、`video_codec="none"`、`audio_codec="flac"`。Opus 固定 48000 Hz；声道最多 2；FLAC 容器只接受 FLAC 编码。

### 3.1 `mediakit_ping`

```json
{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"mediakit_ping","arguments":{}}}
```

返回文本示例：`Z-MediaStudio MCP 在线 · 引擎 Z-MediaKit · 版本 1.0.0 · 工具 7 个`；`structuredContent` 含 `tools: 7`。

### 3.2 `mediakit_probe`

```json
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"mediakit_probe","arguments":{"path":"demo.mp4"}}}
```

返回格式识别结果、容器描述与各轨道（类型 / 编码 / 分辨率 / 采样率 / 声道 / 样本数 / 时长），编码名形如 `H.264 / AVC`、`AAC`。

### 3.3 `mediakit_format_center`

```json
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"mediakit_format_center","arguments":{"filter":"flac"}}}
```

返回 Z-MediaKit FormatCenter 的 11 个格式档案与能力矩阵（可按关键字过滤）。

### 3.4 `mediakit_mux_raw`

```json
{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"mediakit_mux_raw","arguments":{"video_path":"v.h264","audio_path":"a.aac","output_path":"out.mp4","format":"mp4","fps_num":30,"fps_den":1,"audio_codec":"auto"}}}
```

### 3.5 `mediakit_demux`

```json
{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"mediakit_demux","arguments":{"input_path":"demo.mp4","video_output":"v.h264","audio_output":"a.raw"}}}
```

### 3.6 `mediakit_transcode_audio`

```json
{"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"mediakit_transcode_audio","arguments":{"input_path":"tone.flac","output_path":"tone_mp3.mp4","codec":"mp3","container":"auto","sample_rate":44100,"channels":2,"bitrate_kbps":192}}}
```

### 3.7 `mediakit_generate_demo`

```json
{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"mediakit_generate_demo","arguments":{"output_path":"demo.mp4","format":"mp4","video_codec":"h264","audio_codec":"aac","width":160,"height":120,"frames":30,"fps":30,"qparam":28}}}
```

## 4. 最小调用序列

```powershell
$h = @{ Authorization = 'Bearer mediastudio-demo-token' }
$u = 'http://127.0.0.1:19931/mcp'
Invoke-RestMethod -Method Post -Uri $u -Headers $h -ContentType 'application/json' -Body '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"demo","version":"1"}}}'
Invoke-RestMethod -Method Post -Uri $u -Headers $h -ContentType 'application/json' -Body '{"jsonrpc":"2.0","method":"notifications/initialized"}'
Invoke-RestMethod -Method Post -Uri $u -Headers $h -ContentType 'application/json' -Body '{"jsonrpc":"2.0","id":2,"method":"tools/list"}'
Invoke-RestMethod -Method Post -Uri $u -Headers $h -ContentType 'application/json' -Body '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"mediakit_ping","arguments":{}}}'
```

## 5. stdio 传输

`zmediastudio.exe --mcp-stdio`：从标准输入逐行读取 JSON-RPC（每行一条），向标准输出逐行写 JSON 响应；通知不输出；“initialize + tools/list + tools/call” 三行输入即得到三行响应。标准输入首行若带 UTF-8 BOM（PowerShell 5.1 管道）会被自动剥离；日志一律走标准错误，不会污染响应流。

## 6. 接入 Z-AgentHub

```json
{
  "sources": {
    "mcp_servers": [
      {
        "id": "zmediastudio",
        "name": "Z-MediaStudio",
        "language": "pascal",
        "transport": "http",
        "url": "http://127.0.0.1:19921/mcp",
        "headers": { "Authorization": "Bearer mediastudio-demo-token" },
        "risk": "write",
        "timeout_s": 90
      }
    ]
  }
}
```

- Hub 注册的工具名为 `mcp__zmediastudio__mediakit_*`（共 7 个），可在 `GET /api/tools` 查看；经 Hub `/mcp` 调用与直连效果一致。
- `risk=write` 时 Hub 默认拒绝工作区外写入/探测，需把输出放在 Hub 工作区内，或在 Hub 配置显式打开 `security.allow_outside_workspace`。
- 完整配置示例：`integrations/z-agenthub/z_agenthub.zmediastudio.json`；自动验证：`scripts/test-mcp-agenthub.ps1`。