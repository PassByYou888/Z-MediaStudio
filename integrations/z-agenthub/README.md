# 接入 Z-AgentHub

本目录提供把 Z-MediaStudio 的原生 MCP 服务登记到 Z-AgentHub 的现成配置。

## 文件

- `z_agenthub.zmediastudio.json`：在 Z-AgentHub 官方示例配置基础上，于 `sources.mcp_servers` 预置了一条 `zmediastudio` 记录（端口 19931、示例 Token `mediastudio-demo-token`；GUI 启动的 Token 为随机值，请复制界面显示的 Token 替换；命令行用 `--mcp-token=mediastudio-demo-token` 可与配置保持一致）。其余字段（工作区、鉴权、模型等）沿用示例，请按本机情况修改。

## 三步接入

1. 启动 Z-MediaStudio 的 MCP 服务（二选一）：
   - 绿色版/安装版打开界面 → 第 5 页「MCP · Agent」→ 点「启动 MCP 服务」（端口 19931，复制界面 Bearer Token 填入配置）；
   - 命令行无窗口：`zmediastudio.exe --mcp-http --mcp-port=19931 --mcp-token=mediastudio-demo-token`。
2. 使用配置启动 Hub：`python -X utf8 <Z-AgentHub 目录>\src\hub_server.py --config <本目录配置副本>`（或把 `mcp_servers` 条目合并进你现有的 `z_agenthub.json`）。
3. 验证：`curl -H "Authorization: Bearer <hub token>" http://127.0.0.1:<hub 端口>/api/tools`，应看到 13 个 `mcp__zmediastudio__mediakit_*` 工具。

## 关键字段

| 字段 | 值 | 说明 |
|------|----|------|
| `id` | `zmediastudio` | 决定 Hub 暴露的工具前缀 `mcp__zmediastudio__` |
| `name` | `Z-MediaStudio` | 显示名 |
| `language` | `pascal` | 实现语言标签 |
| `transport` | `http` | Streamable HTTP |
| `url` | `http://127.0.0.1:19931/mcp` | 与界面 Token 一同改成实际值 |
| `headers.Authorization` | `Bearer mediastudio-demo-token` | 命令行显式 `--mcp-token` 或改用界面随机 Token |
| `risk` | `write` | 工具会写文件；Hub 默认只允许写工作区内路径 |
| `timeout_s` | `90` | 转码/生成样片留足时间 |

## 注意

- `risk=write` 时 Hub 拒绝工作区外路径；让智能体输出到 Hub 工作区，或在 Hub 配置显式打开 `security.allow_outside_workspace` 并完成二次确认。
- 工具参数名：`video_codec` / `audio_codec`（不是 vcodec / acodec）；纯 FLAC：`format="flac"`, `video_codec="none"`, `audio_codec="flac"`。
- 自动联调：`powershell -NoProfile -ExecutionPolicy Bypass -File ..\..\scripts\test-mcp-agenthub.ps1 -ExePath <zmediastudio.exe> -AgentHubDir <Z-AgentHub 目录>`，会自行起停两个服务并校验 13 工具注册与调用。