# Z-MediaStudio 验证报告

验证对象：`bin\zmediastudio.exe`（v1.1.0，Release，15,162,880 字节，Lazarus 4.8 / FPC 3.2.2 x86_64-win64，0 warnings，SHA-256 `06279D06A385F89987CF1BBBB0F37B4AD6B9D4506034AB8B7B9B5A56656EC044`）。
测试时把 exe 复制到本地临时目录运行（例如 `<run-dir>\zmediastudio.exe`），并以该目录为工作目录。

## 1. 汇总

| 套件 | 命令 | 断言 | 结果 | 原始输出 |
|------|------|------|------|----------|
| CLI / 引擎冒烟 | `--smoke` | 21 | **21 / 21 PASS** | `verification_smoke_raw.txt` |
| 界面冒烟 | `--ui-smoke` | 15 | **15 / 15 PASS** | `verification_ui_smoke_raw.txt` |
| MCP + Z-AgentHub 端到端 | `test-mcp-agenthub.ps1` | 23 | **23 / 23 PASS** | `verification_e2e_agenthub_raw.txt` |
| 真实智能体调用演示 | `demo-agent-call.ps1` | 2 工具调用 | **succeeded** | `agent_call_demo_raw.txt` |

原始输出均位于 `docs/`。

## 2. `--smoke`（21 项）

覆盖：引擎版本与 FormatCenter 档案数、演示样片直编 MP4/MKV/FLAC、探测（识别 `H.264` + `AAC`、轨道数=2）、解封装出 Annex-B 视频与音频裸流、再封装回 MP4 并用探测复核、音频转码 FLAC → MP3/AAC/Opus/FLAC 各链路、以及 **同进程真实回环 HTTP 的 MCP 服务**（`/health`、401、initialize、tools/list、tools/call）。回环客户端使用 `ssockets.TInetSocket` 手写 HTTP 请求，服务器运行在独立线程，24 秒内完成全部检查并退出（退出码 0）。

## 3. `--ui-smoke`（15 项）

在真实窗体上运行一遍演示流程后检查（以工作目录为相对根运行，报告为纯断言文本）：

1. `PageMain` 有 4 个页签
2. 探测轨道表已由真实探测填充（≥3 行且非占位文字）
3. 探测报告文本 > 6 行
4. 封装/解封装日志同时含 `[解封装]` 与 `[封装]` 记录
5. 转码日志含「转码完成」
6. MCP 工具表 8 行（表头 + 7 个工具）
7. MCP 服务已启动（`FMcpServer.Started`）
8. MCP 日志含 `initialize` 与 `tools/call`
9. 主题切换后窗体颜色改变
10. 再次切换恢复原色
11. 批量转码队列有 2 个任务行
12. 队列进度条到达 100
13. 队列两行状态均为「完成」
14. 转码日志含「队列结束：成功 2」
15. 预取消队列后等待中任务被跳过并标记「已取消」

报告写入 `ui_smoke.txt`，`failed=0`、`RESULT: PASS`，退出码 0。

## 4. MCP + Z-AgentHub 端到端（23 项）

脚本 `scripts/test-mcp-agenthub.ps1` 自行完成：生成临时目录、启动 `zmediastudio.exe --mcp-http`（随机 21000+ 端口、随机 token）、以临时配置启动 `python -X utf8 <Z-AgentHub 目录>\src\hub_server.py`，逐项断言：

1. MCP 服务标准错误出现 ready 行
2. `GET /health` 返回 ok 且 tools=7
3. 缺 token → 401
4. 错 token → 401
5. initialize 回显协议 2025-06-18 与 serverInfo `zmediastudio-mcp`
6. `notifications/initialized` → 202 空体
7. `tools/list` 返回 7 个 `mediakit_*` 工具
8. 畸形 JSON → JSON-RPC `-32700`
9. `mediakit_ping` → `isError=false` 且含服务横幅
10. `mediakit_generate_demo` 写出 MP4
11. `mediakit_probe` → tracks=2 且含 `H.264` 与 `AAC`
12. `mediakit_generate_demo` 写出纯 FLAC 音频
13. `mediakit_transcode_audio` FLAC → MP3（MP4 容器）
14. 未知工具 → `isError=true`
15. stdio 模式 3 行输入 → 3 行 JSON-RPC 响应（stdout 无杂音）
16. Z-AgentHub HTTP 服务带鉴权启动
17. Hub `GET /api/tools` 注册 7 个 `mcp__zmediastudio__mediakit_*` 工具
18. Hub `/mcp` initialize → serverInfo `z-agenthub`
19. Hub `/mcp` tools/list 暴露 Z-MediaStudio 工具
20. 经 Hub 调 `mediakit_ping` 返回引擎横幅
21. 经 Hub 调 `mediakit_generate_demo` 创建文件
22. 经 Hub 调 `mediakit_probe` 报告 tracks=2
23. 经 Hub 调 `mediakit_transcode_audio` FLAC → MP3

联调中确认的 Hub 行为：`risk=write` 的 server 只能写 Hub 工作区（`$HubWs`）内路径，越界会被拒绝；工具参数名是 `video_codec` / `audio_codec`。

### 4.1 真实智能体调用演示

脚本 `scripts/demo-agent-call.ps1` 用本机 OpenAI 兼容模型（`local/qwen3-4b-instruct-2507`）驱动 Z-AgentHub 智能体，自动调用 `mcp__zmediastudio__mediakit_generate_demo` 与 `mediakit_probe` 生成并探测 8,131 字节 MP4 样片，任务 `succeeded`。拓扑、结果与复现命令见 [`agent_demo.md`](agent_demo.md)，已脱敏的完整任务 JSON 见 `agent_call_demo_raw.txt`。

### 4.2 调试记录：畸形 JSON 一项曾为 FAIL 的原因

初版脚本有一次 22/23：断言「malformed JSON → 200 + -32700」收到的是 400 + `{"jsonrpc":"2.0","id":null,"error":{"code":-32700,"message":"空请求体"}}`。最小序列（PS 5.1 直连）却是 200 + Parse error `-32700`，排查发现服务端行为并无问题——脚本里 `Mcp-Post` 函数漏传 `RawBody` 参数（只有 `Invoke-HttpJson` 支持），导致畸形请求被当作「空 Payload」发送，服务端如实返回 400 空请求体。给 `Mcp-Post` 补上 `RawBody` 并透传后，该项通过，全套 23/23。

## 5. 截图

10 张实机截图位于 `docs/screenshots/`（4 页签浅/深色 + 关于浅/深色），由最终 exe 的 `--demo-shot` / `--about-shot` 生成，已逐张目检：无其他窗口遮挡、无截断错位、深色主题无残留白块（原生控件已知限制除外）。v1.1.0 重新生成并目检了音频转码页的浅/深色截图（`03_transcode_audio_light.png`、`07_transcode_audio_dark.png`），画面包含批量队列面板、100% 进度条与两行「完成」状态。

## 6. 安装程序验收

见 [`installer_verification.md`](installer_verification.md)：ZInstaller2.0 Builder 打包（5 包 / 41 文件）、产物清单、`--silent` 静默安装到本地临时目录后的版本、`--smoke`、`--ui-smoke` 与 SHA-256 一致性验收记录。

## 7. 未覆盖 / 已知缺口

- 仅 Win64 实测；未在 Linux/macOS 上构建本工具（见 `PLATFORM_COMPATIBILITY.md`）。
- MCP HTTP 服务未做 TLS、未做多客户端压测（设计为本机单智能体使用）。
- 未对音频转码做主观听感评价，只验证容器/轨道参数、样本数、输出字节数等客观指标。
- `--ui-smoke` 不检查像素级截图内容，截图仅人工目检。

## 8. 复现命令

```powershell
Copy-Item bin\zmediastudio.exe <run-dir>\zmediastudio.exe -Force
Set-Location <run-dir>
.\zmediastudio.exe --smoke
.\zmediastudio.exe --ui-smoke=<run-dir>\ui_smoke.txt
powershell -NoProfile -ExecutionPolicy Bypass -File <仓库目录>\scripts\test-mcp-agenthub.ps1 -ExePath <run-dir>\zmediastudio.exe -AgentHubDir <Z-AgentHub 目录>
pwsh -NoProfile -File <仓库目录>\scripts\demo-agent-call.ps1 -ExePath <run-dir>\zmediastudio.exe -AgentHubDir <Z-AgentHub 目录>
```