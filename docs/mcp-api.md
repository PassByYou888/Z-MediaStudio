# Z-MediaStudio 原生 MCP API 参考

- 服务名：`zmediastudio-mcp` · 标题：`Z-MediaStudio` · 版本：`2.0.0`
- 协议版本：MCP `2025-06-18`（initialize 时回显该版本）
- 传输：Streamable HTTP（`POST /mcp`）+ stdio（`--mcp-stdio`）
- 默认监听：`127.0.0.1:19931`（GUI MCP 页与 `--mcp-http` 一致）；可用 `--mcp-host`、`--mcp-port`、`--mcp-token` 修改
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
{"ok":true,"service":"zmediastudio-mcp","title":"Z-MediaStudio","version":"2.0.0","transport":"streamable-http","tools":13,"requests":12,"uptime_note":"hosted by Z-MediaStudio LCL app / CLI"}
```

### 1.2 状态码细则

- 请求体为空：HTTP 400，body 为 JSON-RPC `-32700`（「空请求体」）。
- 请求体非空但非法 JSON：HTTP 200，body 为 JSON-RPC `-32700`（Parse error）。
- 404 / 405 返回普通 JSON：`{"ok":false,"error":"not_found","message":"..."}` 或 `method_not_allowed`。

## 2. JSON-RPC 方法

| 方法 | 说明 | 结果 |
|------|------|------|
| `initialize` | 握手 | 协议 / capabilities / serverInfo / instructions |
| `notifications/*` | 通知 | HTTP 202 空体 |
| `ping` | 探活 | `{}` |
| `tools/list` | 列出 13 个工具 | `{ tools: [ ... ] }` |
| `tools/call` | 调用工具 | 见 2.3 |
| `resources/list` | 空列表 | `{ resources: [] }` |
| `prompts/list` | 空列表 | `{ prompts: [] }` |
| `logging/setLevel` | 接受并忽略 | `{}` |

### 2.1 `initialize` 结果

```json
{"protocolVersion":"2025-06-18","capabilities":{"tools":{}},"serverInfo":{"name":"zmediastudio-mcp","title":"Z-MediaStudio","version":"2.0.0"}}
```

### 2.2 `tools/list` 结果

每个工具含 `name`、`title`、`description`、`inputSchema`（JSON Schema，`type: object`）。

### 2.3 `tools/call` 结果

```json
{"content":[{"type":"text","text":"<结果文本>"}],"isError":false,"structuredContent":{"ok":true,"tool":"<工具名>","summary":"<摘要>"}}
```

`mediakit_ping` 的 `structuredContent` 额外带 `tools: 13`。

错误码：`-32700` 解析失败；`-32601` 方法不存在；`-32602` 参数错误；未知工具返回正常结果但 `isError: true`。

## 3. 工具一览（13 个）

| 工具 | 作用 | 必填参数 |
|------|------|----------|
| `mediakit_ping` | 服务探活与版本 | 无 |
| `mediakit_probe` | 媒体探测与轨道解析 | `path` |
| `mediakit_format_center` | 格式与能力矩阵 | 无 |
| `mediakit_mux_raw` | 裸流封装进容器 | `output_path` |
| `mediakit_demux` | 容器解封装为裸流 | `input_path` |
| `mediakit_transcode_audio` | 音频转码 | `input_path` `output_path` `codec` |
| `mediakit_generate_demo` | 合成演示样片 | `output_path` |
| `mediakit_transcode_video` | 视频转码 H.264/H.265 | `input_path` `output_path` |
| `mediakit_play_open` | 共享播放器打开文件 | `path` |
| `mediakit_play_control` | 播放控制与状态 | `action` |
| `mediakit_stream_push` | RTMP/RTSP 推流 | `url` `input_path` |
| `mediakit_stream_pull` | 拉流录制落盘 | `url` `output_path` |
| `mediakit_stream_server` | 内置中继启停/状态 | `action` |

### 3.1 基础工具参数

- `mediakit_probe.path`：本地文件绝对路径。
- `mediakit_format_center.filter`：可选关键字，如 `mp4` / `aac` / `opus`。
- `mediakit_mux_raw`：`video_path` 与 `audio_path` 至少一项；`format` 取 `mp4` / `mkv` / `flac`（默认 `mp4`）；`fps_num`=30、`fps_den`=1；`audio_codec` 取 `auto` / `mp3` / `aac` / `flac` / `opus`。
- `mediakit_demux`：`video_output` 与 `audio_output` 至少一项。
- `mediakit_transcode_audio`：`codec` 取 `mp3` / `aac` / `flac` / `opus`；`container` 取 `auto` / `mp4` / `mkv` / `flac`；`sample_rate`、`channels`、`bitrate_kbps` 省略或 0 保持源/默认。
- `mediakit_generate_demo`：`format` 取 `mp4` / `mkv` / `flac`；`video_codec` 取 `h264` / `h265` / `none`；`audio_codec` 取 `mp3` / `aac` / `flac` / `opus` / `none`；`width`=160、`height`=120、`frames`=30、`fps`=30、`qparam`=28。

### 3.2 视频转码 `mediakit_transcode_video`

- `input_path`*、`output_path`*：输入支持 MP4/MKV 的 H.264/H.265 视频轨；输出 MP4 或 MKV。
- `format`：`mp4` / `mkv`，省略按输出扩展名推断。
- `video_codec`：`h264` / `h265`，默认 `h264`。
- `audio_codec`：`aac` / `mp3` / `flac` / `opus` / `none`，默认 `aac`；`none` 丢弃音频。
- `quality`：QParam 10-40，越小越清晰，默认 24。
- `bitrate_kbps`：音频码率，默认 128。
- 约束：MP4 输出不接受 FLAC/Opus 音轨，请改用 MKV；解码时长上限 600 秒。

### 3.3 共享播放器 `mediakit_play_open` / `mediakit_play_control`

- `mediakit_play_open`：`path`*、`autoplay`（默认 false）。与桌面播放器同一实例，打开后预解码并返回轨道、帧数、时长。
- `mediakit_play_control`：`action`* 取 `play` / `pause` / `stop` / `seek` / `volume` / `status`；`seconds` 用于 seek；`volume` 取 0-1。
- 共享状态：智能体打开后，人类切到播放器页可直接继续播放/暂停/跳转。

### 3.4 流媒体 `mediakit_stream_push` / `pull` / `server`

- `mediakit_stream_push`：`url`*、`input_path`*；`protocol` 取 `rtmp` / `rtsp`（默认 `rtmp`）；`realtime`（默认 true）；`timeout_ms`（默认 15000）。使用原生推流客户端，无外部进程。
- `mediakit_stream_pull`：`url`*、`output_path`*；`protocol` 取 `rtmp` / `rtsp`；`duration_seconds` 默认 8；`timeout_ms` 默认 5000。先写入 MP4/MKV，再可在播放器预览。
- `mediakit_stream_server`：`action`* 取 `start` / `stop` / `status`；`protocol` 取 `rtmp` / `rtsp`；`host` 默认 `127.0.0.1`；`port` 默认 RTMP 1935 / RTSP 8554。与 UI 共享同一个中继实例。

## 4. 调用示例

```json
{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"mediakit_ping","arguments":{}}}
```

```json
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"mediakit_transcode_video","arguments":{"input_path":"<媒体目录>\\demo.mp4","output_path":"<媒体目录>\\out.mkv","format":"mkv","video_codec":"h265","audio_codec":"opus","quality":24,"bitrate_kbps":128}}}
```

```json
{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"mediakit_play_open","arguments":{"path":"<媒体目录>\\out.mkv","autoplay":true}}}
```

```json
{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"mediakit_stream_server","arguments":{"action":"start","protocol":"rtmp","host":"127.0.0.1","port":1935}}}
```

```json
{"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"mediakit_stream_push","arguments":{"url":"rtmp://127.0.0.1:1935/live/demo","input_path":"<媒体目录>\\demo.mp4","realtime":false}}}
```

## 5. Z-AgentHub 接入

在 Hub 配置的 `sources.mcp_servers` 中加入：

```json
{
  "id": "zmediastudio",
  "name": "Z-MediaStudio",
  "language": "pascal",
  "transport": "http",
  "url": "http://127.0.0.1:19931/mcp",
  "headers": { "Authorization": "Bearer <token>" },
  "risk": "write",
  "timeout_s": 90
}
```

Hub 会把工具注册为 `mcp__zmediastudio__mediakit_*`。`risk=write` 时 Hub 默认限制输出在工作区内；视频转码、批量音频、演示片生成属于较长任务，建议 `timeout_s >= 90`。现成配置与说明见 `integrations/z-agenthub/`。

## 6. 说明与边界

- 所有路径均为本机绝对路径；工具会写文件，请仅在可信本机使用并妥善保管 Token。
- MCP 与 UI、CLI 共享 Core、共享播放器、共享中继实例，状态互通。
- 不提供公网 TLS、多租户或远程身份认证；默认只绑定 `127.0.0.1`。
- stdio 模式每行一条 JSON-RPC，响应写入 stdout，日志写入 stderr。