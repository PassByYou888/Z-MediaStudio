# Z-MediaStudio

> **Z 系开源项目导航**：[能力页](https://zpascal.net/capability/z-mediastudio.html) · [zpascal.net](https://zpascal.net/) · 引擎 [Z-MediaKit](https://github.com/PassByYou888/Z-MediaKit) · 智能体中枢 [Z-AgentHub](https://github.com/PassByYou888/Z-AgentHub) · 镜像 [Gitee](https://gitee.com/PassByYou888/Z-MediaStudio) · [Issues](https://github.com/PassByYou888/Z-MediaStudio/issues)

> 中文版：[README.md](README.md) | English: [README_en.md](README_en.md) · 摘要：[llms.txt](llms.txt)

**Z-MediaStudio 3.0 是纯 Pascal 原生媒体引擎 Z-MediaKit 的全能媒体工作台桌面扩展**：把视频转码、音频转码与批量队列、封装解封装、本地视频/音频播放、RTMP/RTSP 推流、拉流录制与内置中继服务，统一包装成一套独立桌面程序；v3 起**媒体任务全部子进程化**——由 `zShell` 派生 worker 子进程、经 `ZIPC` + LingoFuse RPC 调度，并可选接入 FFmpeg 桥接子进程（`off / auto / always`，遇原生不支持自动回退）；程序内部**原生内置 13 工具 MCP 服务**，可直接接入 **Z-AgentHub**。

一句话：**功能实体是 Z-MediaKit 引擎，对外两张脸——给人操作的渲染式 UI，给智能体调用的 MCP API；重活都在独立 worker 子进程里跑，FFmpeg 是可选后端、不随包捆绑。**

> v3.0 变更详见 [`docs/release_notes_3.0.0.md`](docs/release_notes_3.0.0.md) 与 [`docs/DESIGN.md`](docs/DESIGN.md)、[`docs/v3_MULTIPROCESS_ARCHITECTURE.md`](docs/v3_MULTIPROCESS_ARCHITECTURE.md)。
> 运行时需要 `zmediastudio.exe` 与 `z_ipc_64.dll` 同目录。

| 能力 | UI 入口 | 智能体工具 |
|---|---|---|
| 视频转码 H.264/H.265 | 转换 · 视频转码 | `mediakit_transcode_video` |
| 音频转码与批量队列 | 转换 · 音频转码 | `mediakit_transcode_audio` |
| 裸流封装 / 容器解封装 | 转换 · 封装解封装 | `mediakit_mux_raw` / `demux` |
| 本地视频、音频播放 | 播放器 | `mediakit_play_open` / `play_control` |
| RTMP/RTSP 推流 | 流媒体 · 推流 | `mediakit_stream_push` |
| 拉流落盘录制 | 流媒体 · 拉流 | `mediakit_stream_pull` |
| 内置流媒体中继 | 流媒体 · 中继服务 | `mediakit_stream_server` |
| 探测、格式矩阵、演示片 | 命令行 / 播放器演示片 | `probe` / `format_center` / `generate_demo` |

- `src/`：桌面本体，LCL 宿主窗体（`.lfm` + `.pas` 成对）+ GDI+ 自绘主壳；14 个 `.pas` 单元
- `mediakit/`：Z-MediaKit 引擎单元（容器、编解码、播放器、RTMP/RTSP、网络）
- `dep/`：Z 系依赖闭包，共 492 个文件
- `integrations/z-agenthub/`：Z-AgentHub 预置接入配置
- `scripts/`：MCP + Z-AgentHub 端到端联调脚本
- `docs/`：UI 设计、架构、MCP API、验证报告与 18 张实机截图
- 许可：**GPL-3.0-or-later**，见 [`LICENSE`](LICENSE) 与 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)

---

## 1. 界面实拍

全部截图由程序自身渲染表面导出（`--demo-shot` + `--shot-page` + `--shot-theme` + `--shot-tab` + `--shot-demo`），不是后期合成，也不依赖桌面抓屏。

### v3.0（当前版本，七页渲染式界面 · 含进程总线页）

**总览**（深色 / 浅色）：

![总览 · 深色 v3](docs/screenshots_v3/01_overview_dark.png)
![总览 · 浅色 v3](docs/screenshots_v3/11_overview_light.png)

**进程总线**（v3 新增，深色 / 浅色）——统计卡、进程拓扑、FFmpeg 策略切换与总线轨迹：

![进程总线 · 深色](docs/screenshots_v3/02_process_dark.png)
![进程总线 · 浅色](docs/screenshots_v3/12_process_light.png)

**播放器**（深色 / 浅色）：

![播放器 · 深色 v3](docs/screenshots_v3/03_player_dark.png)
![播放器 · 浅色 v3](docs/screenshots_v3/13_player_light.png)

**转换 · 视频转码（经 worker 子进程执行）**：

![视频转码 · 深色 v3](docs/screenshots_v3/04_convert_dark.png)

**MCP · Agent** 与 **关于**（深色）：

![MCP · 深色 v3](docs/screenshots_v3/05_mcp_dark.png)
![关于 · 深色 v3](docs/screenshots_v3/06_about_dark.png)

### v2.0（历史存档）

**总览**（深色 / 浅色）：

![总览 · 深色](docs/screenshots/01_overview_dark.png)
![总览 · 浅色](docs/screenshots/11_overview_light.png)

**播放器**（深色 / 浅色）：

![播放器 · 深色](docs/screenshots/02_player_dark.png)
![播放器 · 浅色](docs/screenshots/12_player_light.png)

**转换 · 视频转码**：

![视频转码 · 深色](docs/screenshots/03_convert_video_dark.png)

**转换 · 音频批量队列**（深色 / 浅色）：

![音频批量队列 · 深色](docs/screenshots/04_convert_audio_dark.png)
![音频批量队列 · 浅色](docs/screenshots/13_convert_audio_light.png)

**转换 · 封装解封装**（深色 / 浅色）：

![封装解封装 · 深色](docs/screenshots/05_convert_mux_dark.png)
![封装解封装 · 浅色](docs/screenshots/14_convert_mux_light.png)

**流媒体 · 推流 / 拉流 / 内置中继**：

![推流 · 深色](docs/screenshots/06_stream_push_dark.png)
![拉流 · 深色](docs/screenshots/07_stream_pull_dark.png)
![内置中继 · 深色](docs/screenshots/08_stream_server_dark.png)
![内置中继 · 浅色](docs/screenshots/16_stream_server_light.png)

**MCP · Agent**（深色 / 浅色）：

![MCP · 深色](docs/screenshots/09_mcp_dark.png)
![MCP · 浅色](docs/screenshots/17_mcp_light.png)

**关于**（深色 / 浅色）：

![关于 · 深色](docs/screenshots/10_about_dark.png)
![关于 · 浅色](docs/screenshots/18_about_light.png)

另有浅色推流截图 `15_stream_push_light.png`。界面设计细节见 [`docs/UI_PRODUCT_DESIGN.md`](docs/UI_PRODUCT_DESIGN.md) 与 [`docs/UI_DESIGN.md`](docs/UI_DESIGN.md)。

---

## 2. 下载与安装

**方式 A：安装程序**（推荐普通用户）

到 [Releases](https://github.com/PassByYou888/Z-MediaStudio/releases) 下载 `Z-MediaStudio-Setup-2.0.0-win64.zip`，解压后运行安装程序。由 ZInstaller2.0 打包，安装后开始菜单与安装目录包含 `zmediastudio.exe`。

**方式 B：绿色版**

下载 Release 中的 `zmediastudio.exe` 直接运行；Win64 原生程序，不依赖 FFmpeg、不写注册表、不联网。

**方式 C：源码编译**（Windows + Lazarus 4.x / FPC 3.2.2）

```powershell
pmmake pmmake.pms --build --mode=Release   # 产物：bin\zmediastudio.exe
```

也可用 Lazarus IDE 打开 `src/zmediastudio.lpi` 编译。首次点「启动 MCP 服务」时系统防火墙可能询问本机监听权限。

---

## 3. 桌面界面怎么用

界面采用 **LCL 宿主 + GDI+ 自绘渲染主壳**：顶栏双主题切换、左侧六页导航、右侧检查器、底部后台任务条与状态栏；浅色 / 深色整窗统一切换。

1. **总览**：快捷操作直达打开媒体、视频转码、音频批量转码、流媒体中心；能力卡展示引擎矩阵与 MCP 入口。
2. **播放器**：打开本地 MP4 / MKV / FLAC，原生解码显示视频帧或音频波形；支持播放、暂停、停止、进度跳转、音量滑杆；右侧检查器显示状态、位置、解码帧、轨道参数。
3. **转换**：
   - 视频转码：输入/输出 MP4/MKV，H.264/H.265，音频 AAC/MP3/FLAC/Opus/无音频，画质 QParam 与音频码率可调；
   - 音频批量队列：加入多个文件后顺序转码，状态列显示等待 / 转码中 / 完成 / 失败 / 取消；
   - 封装解封装：裸流 ↔ 容器（MP4/MKV/FLAC），含解封装输出裸流。
4. **流媒体**：推流（RTMP/RTSP、实时时间轴或尽快发送）、拉流录制（时长上限、完成后预览）、内置中继服务（同进程 RTMP/RTSP 服务，支持先推后拉或先拉后推环回）。
5. **MCP · Agent**：启动内置 HTTP 服务（默认 `127.0.0.1:19931`），显示 Bearer Token、端点、13 个工具清单、实时请求日志与请求计数；可复制端点信息到 Z-AgentHub。
6. **关于**：版本、引擎、架构、开源链接与运行环境说明。

所有长任务在后台线程执行，界面不阻塞；底部任务条显示当前进度并支持取消。程序关闭时自动停止 MCP 服务与流媒体中继。

---

## 4. 原生 MCP API 与 Z-AgentHub

### 4.1 启动

- GUI：第五页点「启动 MCP 服务」，复制 Bearer Token（默认端口 `19931`）。
- 命令行 HTTP：

```powershell
zmediastudio.exe --mcp-http --mcp-host=127.0.0.1 --mcp-port=19931 --mcp-token=my-secret
```

- stdio 宿主：`zmediastudio.exe --mcp-stdio`。

协议 MCP `2025-06-18`，Streamable HTTP，端点 `POST /mcp`，健康检查 `GET /health`；Bearer 鉴权失败返回 401。完整方法表与 13 个工具参数 schema 见 [`docs/mcp-api.md`](docs/mcp-api.md)。

### 4.2 接入 Z-AgentHub

1. 启动 Z-MediaStudio MCP 服务，记下端口与 Token；
2. 在 Z-AgentHub 的 `sources.mcp_servers` 增加：

```json
{
  "id": "zmediastudio",
  "name": "Z-MediaStudio",
  "transport": "http",
  "url": "http://127.0.0.1:19931/mcp",
  "headers": { "Authorization": "Bearer <你的 Token>" },
  "risk": "write",
  "timeout_s": 90
}
```

3. 重启 Hub，`/api/tools` 会出现 13 个 `mcp__zmediastudio__mediakit_*` 工具；智能体可直接探测文件、视频/音频转码、控制播放器、推拉流与中继。

接入示例文件见 [`integrations/z-agenthub/`](integrations/z-agenthub/README.md)。自动化联调脚本：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\test-mcp-agenthub.ps1 -ExePath bin\zmediastudio.exe -AgentHubDir <Z-AgentHub 目录>
```

---

## 5. 命令行

```
GUI:        zmediastudio.exe [--theme=light|dark] [--page=0..5] [--mode=...]
            [--demo-shot=<png>] [--shot-page=0..5] [--shot-theme=light|dark]
            [--shot-tab=0..2] [--shot-demo=player|video|audio|mux|stream|streamserver|mcp]
            [--ui-smoke=<txt>]
CLI modes:
  --help | --version
  --smoke
  --probe=<file>
  --format-center [--filter=<kw>]
  --mux / --demux / --transcode / --gen-demo
  --transcode-video --in=<file> --out=<file> [--format=mp4|mkv] [--vcodec=h264|h265]
  --play-info --in=<file>
  --stream-push --url=<rtmp/rtsp> --in=<file> [--protocol=rtmp|rtsp]
  --stream-pull --url=<rtmp/rtsp> --out=<file> [--duration=8]
  --mcp-http [--mcp-host=127.0.0.1] [--mcp-port=19931] [--mcp-token=<token>]
  --mcp-stdio
```

实际参数以 `zmediastudio.exe --help` 为准。

---

## 6. 验证与质量

| 验证项 | 断言 | 结果 | 原始输出 |
|---|---|---|---|
| v2 引擎与 MCP 冒烟 | 32 | 32 / 32 PASS | `verification_smoke_raw.txt` |
| v2 渲染 UI 冒烟 | 6 页 | 全部 PASS | `verification_ui_smoke_raw.txt` |
| 深浅主题实机截图 | 18 张 | 全部生成 | `docs/screenshots/` |
| v1.1 兼容联调留档 | 23 | 23 / 23 PASS | `verification_e2e_agenthub_raw.txt` |

v2 `--smoke` 覆盖视频转码 H.264+AAC MP4 / H.265+Opus MKV、播放器解码 12 帧、RTMP 中继启动、推流 45 视频/66 音频、拉流录制 111 样本并探测 2 轨、MCP 13 工具 HTTP 环回。详见 [`docs/verification.md`](docs/verification.md)。

---

## 7. 架构

```
             ┌──────────── Z-MediaStudio.exe（单文件 Win64）────────────┐
人类 ───────▶│  LCL 宿主 Main.lfm/.pas（PaintBox + 隐藏 TEdit + 定时器）  │
             │        │ Paint / Mouse / Tick                          │
             │        ▼                                               │
             │  MediaKitStudio.Shell（六页渲染、命中、交互、任务状态）    │
             │        │ GDI+ 抗锯齿表面（Render + GdiPlus）            │
             │        ▼                                               │
             │  Core / Video / Audio / Playback / Stream / Tasks  │
             │        │                                               │
             │        ▼                                               │
             │  mediakit/ + dep/（Z-MediaKit · 纯 Pascal · 无 FFmpeg） │
             │                                                        │
智能体 ─────▶│  Mcp（13 工具 · HTTP + stdio · Bearer）                 │
             │        └── 与 UI、CLI 共享 Core、共享播放器、共享中继    │
             └────────────────────────────────────────────────────────┘
```

单元职责与线程模型见 [`docs/architecture.md`](docs/architecture.md)。

---

## 8. 已知限制

- 仅发布 **Win64** 版本（LCL / Windows）。
- 视频转码解码时长上限 600 秒，音频声道最多 2 路；MP4 输出不接受 FLAC/Opus 音轨（请用 MKV）。
- 播放器按容器时间轴解码，非超低延迟直播播放器；拉流先落盘再预览。
- 内置 RTMP/RTSP 中继面向本机与局域网联调，不提供公网 TLS / 鉴权。
- MCP 默认只绑定 `127.0.0.1`，设计为本机智能体入口。
- 不包含 FFmpeg，也不启动任何外部媒体进程。

---

## Z 系工具体系与仓库互链

- 工具体系底座：Z-AgentHub（含 Z-AgentHub RAG 信息支持子系统）。
- 依赖 Z-AgentHub 的工具：Z-AgentHub RAG、Z-AgentChat、ZSearch Studio、zWiki-LF。
- 层级关系：Z-AgentChat 是最高层应用；其下为中间层 ZSearch Studio；底座为 Z-AgentHub（含 RAG）。
- 检索链路：Z-AgentChat 触发搜索时，把搜索请求转给 ZSearch Studio；ZSearch Studio 按当前环境决定是否检索 zWiki-LF，并同时把查询转给 Z-AgentHub RAG。
- 本仓库定位：本仓库是 Z 系工具体系中的工具之一，不直接参与 Z-AgentChat → ZSearch Studio → zWiki-LF / Z-AgentHub RAG 的检索链。

### 其他 Z 系工具仓库

- Z-Studio Desktop：https://github.com/PassByYou888/Z-Studio
- Z-AgentHub（含 RAG）：https://github.com/PassByYou888/Z-AgentHub
- Z-AgentChat：https://github.com/PassByYou888/Z-AgentChat
- ZSearch Studio：https://github.com/PassByYou888/ZSearch-Studio
- Z.ImLang Studio：https://github.com/PassByYou888/Z-ImLang
- zCaption Studio（zCaption-LF）：https://github.com/PassByYou888/zCaption-LF
- zWiki-LF：https://github.com/PassByYou888/zWiki-LF
- zFileTunnel-LF：https://github.com/PassByYou888/zFileTunnel-LF
- Z-Snap：https://github.com/PassByYou888/Z-Snap
- zSDCPP-LF（zSDStudio）：https://github.com/PassByYou888/zSDCPP-LF
- zShell（远程执行工作室）：https://github.com/PassByYou888/zShell

## 9. 许可

- 本项目以 **GPL-3.0-or-later** 发布，全文见 [`LICENSE`](LICENSE)。
- 引擎与依赖来自 Z-MediaKit，第三方归属见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) 与 [`LICENSES/`](LICENSES/README.md)。
- H.264/AVC、H.265/HEVC、AAC、MP3 等标准涉及独立专利许可；商业分发编解码器前请自行评估。