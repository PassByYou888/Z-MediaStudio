# Z-MediaStudio 验证报告（v2.0.0）

验证对象：`bin\zmediastudio.exe`（v2.0.0，Release，15,114,752 字节，Lazarus 4.8 / FPC 3.2.2 x86_64-win64，0 errors，SHA-256 `6B45EA4205D4440BA7DCC79B95FB415D67DA20F4A7BB7FDDD5169CE3ABFC8653`）。

## 1. 汇总

| 套件 | 命令 | 断言 | 结果 | 原始输出 |
|------|------|------|------|----------|
| v2 引擎与 MCP 冒烟 | `--smoke` | 32 | **32 / 32 PASS** | `verification_smoke_raw.txt` |
| v2 渲染 UI 冒烟 | `--ui-smoke` | 6 页 | **全部 PASS** | `verification_ui_smoke_raw.txt` |
| 深浅主题实机截图 | `--demo-shot` | 18 张 | **全部生成并目检** | `docs/screenshots/` |
| 自动构建 | `build-release.ps1` | 1 次 | **PASS** | 控制台留档 |
| v2 MCP + Z-AgentHub E2E | `test-mcp-agenthub.ps1` | 23 | **23 / 23 PASS** | `verification_e2e_agenthub_raw.txt` |

> v1.1 历史留档见 `verification_e2e_agenthub_v1.1_raw.txt`；v2 端到端包含 13 工具注册、stdio、Hub `/mcp` 代理调用、`generate_demo`、`probe`、`transcode_audio` 全链路。

## 2. `--smoke`（32 项，v2）

覆盖并全部 PASS：

- 引擎与格式：11 个 FormatCenter 档案、演示样片直编 MP4/MKV/FLAC；
- **视频转码**：H.264+AAC → MP4、H.265+Opus → MKV，输出重新探测通过；
- **播放器**：打开生成的 MP4，解码 12 帧视频并报告播放器状态；
- **流媒体**：同进程 RTMP 中继启动，推流 45 视频帧 / 66 音频样本，拉流录制 111 样本并探测到 2 条轨；
- 原有：探测、解封装、再封装、音频转码 FLAC→MP3/AAC/Opus/FLAC；
- **MCP 13 工具**：`/health` 免鉴权、401 鉴权、initialize、tools/list 13 工具、ping/probe/demo/play_open/play_control、未知工具 isError、非法 JSON -32700、未知方法 -32601。

原始输出末行：`checks=32 failed=0 / RESULT: PASS`。

## 3. `--ui-smoke`（6 页 + 状态）

在真实窗口中逐页渲染并模拟点击后检查命中区与后台状态，原始输出：

```
Z-MediaStudio UI smoke report
version=Z-MediaStudio 2.0.0（引擎 Z-MediaKit） page=0 theme=dark
page0 hits=13
page1 hits=14
page2 hits=30
page3 hits=18
page4 hits=13
page5 hits=8
mcp_tools=13
mcp_running=false
stream_running=false
work_idle=true
queue_items=0
```

- 六页（总览 / 播放器 / 转换 / 流媒体 / MCP · Agent / 关于）均可切换、命中区注册完整；
- MCP 页显示 13 个工具；
- 测试结束后后台任务空闲、MCP 与中继均已停止，无残留线程；
- 进程 `bin\zmediastudio.err.txt` 未产生，异常日志为空。

## 4. 实机截图（18 张）

通过 `--demo-shot=<png> --shot-page=<0..5> --shot-theme=dark|light --shot-tab=<n> --shot-demo=<kind>` 由程序自身 GDI+ 渲染表面直接导出，已归档 `docs/screenshots/` 并逐张目检布局、文本、主题配色与示例流程状态。

| 页面 | 深色 | 浅色 |
|------|------|------|
| 总览 | 01_overview_dark | 11_overview_light |
| 播放器 | 02_player_dark | 12_player_light |
| 转换 · 视频转码 | 03_convert_video_dark | — |
| 转换 · 音频队列 | 04_convert_audio_dark | 13_convert_audio_light |
| 转换 · 封装解封装 | 05_convert_mux_dark | 14_convert_mux_light |
| 流媒体 · 推流 | 06_stream_push_dark | 15_stream_push_light |
| 流媒体 · 拉流 | 07_stream_pull_dark | — |
| 流媒体 · 中继 | 08_stream_server_dark | 16_stream_server_light |
| MCP · Agent | 09_mcp_dark | 17_mcp_light |
| 关于 | 10_about_dark | 18_about_light |

## 5. v2 MCP + Z-AgentHub 端到端（23 项）

`powershell -NoProfile -ExecutionPolicy Bypass -File scripts\test-mcp-agenthub.ps1 -ExePath bin\zmediastudio.exe -AgentHubDir <Z-AgentHub>`：真实启动 `zmediastudio.exe --mcp-http`、`--mcp-stdio` 与 Z-AgentHub；校验 `/health` `tools=13`、401 鉴权、initialize、`tools/list` 13 工具、stdio 响应、Hub `/api/tools` 注册 13 个 `mcp__zmediastudio__mediakit_*`、Hub `/mcp` 代理 `ping`/`generate_demo`/`probe`/`transcode_audio`。结果：`RESULT pass=23 fail=0 total=23` / `RESULT zmediastudio mcp + agenthub: PASS`。

## 6. 安装与启动验证

- 安装程序 `dist\Z-MediaStudio-Setup-2.0.0-win64.zip` 由 ZInstaller2.0 生成；静默安装验证与哈希见 `docs/release_notes_2.0.0.md`。
- 安装后直接启动 `zmediastudio.exe`，六个页面与渲染主壳正常，`--smoke` 在安装目录副本上同样 32/32 PASS。

## 7. 复现

```powershell
cmd /c 'bin\zmediastudio.exe --smoke > docs\verification_smoke_raw.txt 2>&1'
cmd /c 'bin\zmediastudio.exe --ui-smoke=docs\verification_ui_smoke_raw.txt'
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\build-release.ps1 -Builder <zInstaller2LCLBuildTool.exe 路径>
```