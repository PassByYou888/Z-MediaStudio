# Z-MediaStudio v3 多进程架构设计（Multiprocess Media Workbench）

> 状态：v3.0.0 已落地（落地范围与验证见 §10）。目标：把 Z-MediaStudio 从「单进程全包」重构为「主进程只做 UI / MCP 网关 + 子进程干所有媒体活」的多进程体系，并引入可选的 FFmpeg 后端。

## 1. 一句话模型

**主进程 = 看得见的遥控器（渲染式 UI + MCP 网关 + 子进程调度器）；所有重活（探测、转码、播放、推流、拉流、FFmpeg 桥）一律跑在独立子进程里。** 子进程由 zShell（`Z.ShellRunner`）拉起与回收；主进程 ↔ 子进程的通讯统一走 ZIPC（共享内存 + 消息队列，`Z.IPC.Helper`）；消息语义采用 LingoFuse 调用范式（`method + JSON 参数 → JSON 结果`），即 **LingoFuse over ZIPC**。

## 2. 进程拓扑

| 进程 | 角色 | 生命周期 | 职责 |
|---|---|---|---|
| Studio Host | 主进程 | 用户会话 | LCL 宿主 + GDI+ 界面、MCP 网关、调度 |
| Engine Worker | `engine` | 每任务一个 | 原生 probe / 转码 / 演示片 / 推拉流 |
| Player Worker | `player` | 按需常驻 | 播放会话与解码器（后续阶段） |
| FFmpeg Bridge | `ffmpeg` | 懒加载常驻 | 唯一能创建 ffmpeg.exe 的进程 |
| Embedded Relay | `relay` | 按需 | 内置 RTMP/RTSP 中继（后续阶段） |

> 角色对应的启动参数为 `--worker-bus --role=<engine|ffmpeg>`。

## 3. 调用协议（LingoFuse over ZIPC）

- RPC 函数名固定为 `lingofuse.call`。
- 请求体（UTF-8 JSON）：

```json
{ "api": "lf-1", "method": "mediakit.transcode.video", "args": { "input": "...", "output": "...", "video_codec": "h264", "audio_codec": "aac", "quality": 24, "bitrate_kbps": 128 } }
```

- 应答体（UTF-8 JSON）：

```json
{ "ok": true, "result": { "ok": true, "summary": "...", "detail": "...", "output_file": "...", "output_bytes": 12345 } }
```

- 队列名：`zms_<hostpid>_<seq>`，每次拉起一个子进程用独立队列，避免串话。
- 就绪握手：主机拉起子进程后以 25ms 间隔轮询 `TIPCClient.Connect`，默认 5s 超时；就绪后先 `studio.ping`。
- 取消：主机侧 `Terminate` 子进程（zShell `Terminate`），客户端调用返回非 `IPC_OK`，任务标记取消。子进程被设计为一次性，取消即回收，不留下半活线程。

## 4. 方法清单

| method | 参数（args） | 返回 |
|---|---|---|
| `studio.ping` | 无 | pong / pid / role / 版本 |
| `mediakit.probe` | `{path}` | Outcome + tracks |
| `mediakit.transcode.video` | input, output, format, 编解码, quality | Outcome |
| `mediakit.transcode.audio` | input, output, codec, rate, bitrate | Outcome |
| `mediakit.generate_demo` | output, format, 尺寸, 帧数, fps | Outcome |
| `mediakit.stream.push` | protocol, url, input, realtime | Outcome |
| `mediakit.stream.pull` | protocol, url, output, duration | Outcome |
| `ffmpeg.ping` | 无 | ok, version |
| `ffmpeg.transcode.video` | 同 video 参数 | ok, exit_code, log |
| `ffmpeg.transcode.audio` | 同 audio 参数 | ok, exit_code, log |

## 5. FFmpeg 后端与回退策略

- 命令行/配置：`--ffmpeg-mode=off|auto|always`，`--ffmpeg=<ffmpeg.exe 路径>`。
  - `off`：只用原生 Z-MediaKit，不启动 FFmpeg Bridge。
  - `auto`（默认）：原生子进程先行；失败且机器上有 ffmpeg 时，自动把同一任务改投 FFmpeg Bridge，结果 `detail` 里记录回退原因。
  - `always`：转码任务直接投 FFmpeg Bridge；找不到 ffmpeg 直接报错并给出可执行提示。
- FFmpeg 路径发现顺序：`--ffmpeg=` / 环境变量 `ZMS_FFMPEG` → 程序目录 `ffmpeg.exe` → `PATH` 中的 `ffmpeg`。
- 参数映射：H.264→`libx264`、H.265→`libx265`、`-crf <quality>`；音频 MP3→`libmp3lame`、AAC→`aac`、FLAC→`flac`、Opus→`libopus`，`-b:a <bitrate>k -ar <rate> -ac <channels>`；`-y` 覆盖输出。
- 安全边界：主进程永不直接启动 ffmpeg；只有 FFmpeg Bridge 子进程通过 zShell 启动它，且全部参数为数组式拼接（不经过 shell 解释器）。

## 6. 依赖闭包新增

- `dep/Z.IPC.API.pas`、`dep/Z.IPC.Helper.pas`（ZIPC Pascal 绑定，MIT，来自 LingoFuse ZNetV2 源）。
- `dep/Z.ShellRunner.pas`（zShell 跨平台 shell runner，MIT）。
- `bin/z_ipc_64.dll`（ZIPC 运行库，随安装包分发）。

## 7. 阶段

1. **v3.0 Phase 1（本次）**：进程总线 + engine worker + ffmpeg bridge + 任务子进程化 + `--mp-smoke` 验证。
2. **v3.0 Phase 2**：播放器 / 流媒体中继常驻 worker、MCP 全量走子进程、UI 按最新知识库重构。
---

## 10. v3.0.0 落地状态（2026-12-27）

- 依赖闭包：`dep/Z.IPC.API.pas`、`dep/Z.IPC.Helper.pas`、`dep/Z.ShellRunner.pas`、`bin/z_ipc_64.dll`（LingoFuse / ZIPC / zShell 副本）。
- 新增/改动单元：`MediaKitStudio.ProcessBus.pas`（总线 + FFmpeg Bridge + 轨迹）、`MediaKitStudio.Theme.pas`（UI token）、`MediaKitStudio.Tasks.pas`（任务经 worker 执行 + FFmpeg 回退）、`MediaKitStudio.Shell.pas`（七页 UI v3）、`MediaKitStudio.Cli.pas`、`MediaKitStudio.Main.pas`、`MediaKitStudio.Core.pas` / `MediaKitStudio.Mcp.pas`（版本 3.0.0）。
- 实测：`--mp-smoke` 9/9 PASS；`--task-smoke` 6/6 PASS（原生 worker、FFmpeg always、auto 回退、off 不回退）；`--ui-smoke` 7 页 PASS；截图 `docs/screenshots_v3/`。
- 范围说明：转码、音频批量队列、封装解封装、推流/拉流、演示片生成走 worker 子进程；播放器本地预览解码、内置中继服务、MCP 处理函数与部分命令行直通路径仍在主进程内，后续版本继续 worker 化。
