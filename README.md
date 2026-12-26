# Z-MediaStudio

> **Z 系开源项目导航**：本项目属于 Z 系开源生态。能力详情页 [Z-MediaStudio 能力页](https://zpascal.net/capability/z-mediastudio.html) · 能力与下载总览 [zpascal.net](https://zpascal.net/) · 引擎仓库 [Z-MediaKit](https://github.com/PassByYou888/Z-MediaKit) · 智能体中枢 [Z-AgentHub](https://github.com/PassByYou888/Z-AgentHub) · 桌面工作台 [Z-Studio](https://zpascal.net/zstudio.html) · 开源主页 [GitHub @PassByYou888](https://github.com/PassByYou888) · 镜像 [Gitee](https://gitee.com/PassByYou888/Z-MediaStudio) · 问题反馈 [Issues](https://github.com/PassByYou888/Z-MediaStudio/issues)

> 中文版：[README.md](README.md) | English version: [README_en.md](README_en.md)

> **开发理念：以人类为中心，借助 AI 的力量。** 离开 AI 之后，人类仍然可以依靠源码、文档和常规工程流程独立接手。

**Z-MediaStudio 是纯 Pascal 多媒体引擎 [Z-MediaKit](https://github.com/PassByYou888/Z-MediaKit) 的桌面工具扩展**：它把引擎已有的容器读写、直编管线与格式中心能力包装成一个**给人操作的独立桌面程序**，同时在程序内部**原生内置 MCP 服务（Streamable HTTP + stdio）**，可以直接接入 **Z-AgentHub** 让智能体发现并调用同一套能力。

一句话：**功能实体只有一个（Z-MediaKit 引擎），对外有两张脸——给人看的 UI，给智能体用的 MCP API。**

| 能力 | 人类入口 | 智能体入口 |
|---|---|---|
| 媒体探测（格式 + 轨道解析） | ① 媒体探测 | `mediakit_probe` |
| 裸流封装（H.264/H.265 + 音频） | ② 封装与解封装 | `mediakit_mux_raw` |
| 容器解封装（MP4/MKV/FLAC） | ② 封装与解封装 | `mediakit_demux` |
| 音频转码与批量队列 | ③ 音频转码 | `mediakit_transcode_audio` |
| 格式与能力矩阵 | CLI `--format-center` | `mediakit_format_center` |
| 演示样片直编（彩条 + 440Hz） | 菜单「生成演示样片并探测」 | `mediakit_generate_demo` |
| 服务探活 | ④ 状态行 | `mediakit_ping` |

- `src/`：Z-MediaStudio 本体，LCL 界面（`.lfm` + `.pas` 成对）、核心封装、MCP 服务与 CLI，共 11 个单元 + 2 个窗体
- `mediakit/`：从 Z-MediaKit 原样复制的 9 个引擎单元（容器 MP4 / MKV / FLAC、编解码调度、直编管线、格式中心）
- `dep/`：从 Z-MediaKit 原样复制的 Z 系依赖闭包（492 个文件：Z 基础库、H.264/H.265、MP3/AAC/FLAC/Opus、MiniAudio、Z.Json 等）
- `integrations/z-agenthub/`：Z-AgentHub 预置接入配置示例
- `scripts/`：MCP + Z-AgentHub 端到端联调脚本（23 项断言）与真实智能体调用演示脚本
- `docs/`：界面设计、架构、MCP API、验证报告与 10 张实机截图
- 许可：**GPL-3.0-or-later**（与 Z-MediaKit 一致；第三方组件归属见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)）
- 英文文档：[`README_en.md`](README_en.md) · 面向 AI 的摘要：[`llms.txt`](llms.txt) · 平台兼容：[`PLATFORM_COMPATIBILITY.md`](PLATFORM_COMPATIBILITY.md)

---

## 1. 界面实拍

**① 媒体探测**（浅色）：左侧轨道表（类型 / 编码 / 分辨率 / 采样率 / 声道 / 时长），右侧完整探测报告。

![媒体探测 · 浅色](docs/screenshots/01_probe_light.png)

**② 封装与解封装**（浅色）：上半部分裸流封装（视频/音频裸流、容器、音频编码、帧率），下半部分容器解封装与执行日志。

![封装与解封装 · 浅色](docs/screenshots/02_mux_demux_light.png)

**③ 音频转码**（浅色）：目标编码 / 输出容器 / 采样率 / 声道 / 码率，批量转码队列面板（任务表、进度条、开始/取消/清空），下方为转码结果日志。

![音频转码 · 浅色](docs/screenshots/03_transcode_audio_light.png)

**④ MCP API · Z-AgentHub**（浅色）：监听地址、端口、Token，一键启停 MCP 服务；左侧 7 个 MCP 工具清单，右侧实时请求日志。

![MCP API · 浅色](docs/screenshots/04_mcp_agenthub_light.png)

**深色主题**（整窗全黑，无保留白块）：

![媒体探测 · 深色](docs/screenshots/05_probe_dark.png)
![封装与解封装 · 深色](docs/screenshots/06_mux_demux_dark.png)
![音频转码 · 深色](docs/screenshots/07_transcode_audio_dark.png)
![MCP API · 深色](docs/screenshots/08_mcp_agenthub_dark.png)

**关于窗口**：

![关于 · 浅色](docs/screenshots/09_about_light.png)
![关于 · 深色](docs/screenshots/10_about_dark.png)

截图由程序自身参数生成（`--demo-shot` / `--about-shot` + `--theme=light|dark`），不是后期合成。界面设计细节见 [`docs/UI_DESIGN.md`](docs/UI_DESIGN.md)。

---

## 2. 下载与安装

**方式 A：安装程序**（推荐给普通用户）

到 [Releases](https://github.com/PassByYou888/Z-MediaStudio/releases) 下载安装包，按向导安装即可，默认安装到用户选择的目录。安装程序由 Z 系安装器体系 ZInstaller2.0 打包，安装后开始菜单/安装目录内有 `zmediastudio.exe`。

**方式 B：绿色版**

下载 Release 中的 `zmediastudio.exe` 直接运行。程序是单文件 Win64 原生程序，不依赖 FFmpeg、不写注册表、不联网。

**方式 C：从源码编译**（Windows + Lazarus 4.x / FPC 3.2.2）

```powershell
cd <仓库目录>
pmmake pmmake.pms --build --mode=Release   # pmmake 需在 PATH 中（Pascal Make 工具）
# 产物：bin\zmediastudio.exe
```

也可以直接用 Lazarus IDE 打开 `src/zmediastudio.lpi` 编译。第一次运行请允许系统防火墙询问（只有点「启动 MCP 服务」时才会监听本机 127.0.0.1）。

---

## 3. 桌面界面怎么用

菜单栏：**文件**（打开媒体文件并探测 / 生成演示样片并探测 / 退出）· **视图**（切换浅色/深色）· **帮助**（关于 Z-MediaStudio）。右上角常驻「深色模式」「关于」按钮，底部状态栏显示最近一次操作结果。

1. **媒体探测**：点「浏览…」选文件（或直接粘贴路径）→「开始探测」。轨道表列出每条轨道的类型、编码、分辨率、采样率、声道、时长；右侧「探测报告」给出格式识别依据与容器详情。没有素材时点「演示样片」，程序会用内置合成器直编一段 MP4 并立即探测它。
2. **封装与解封装**：封装区填视频裸流（H.264/H.265 Annex-B）、音频裸流、输出文件、容器（MP4/MKV/FLAC）、音频编码（自动识别 / MP3 / AAC / FLAC / Opus）、帧率（`30` 或 `30000/1001`）→「开始封装」；解封装区填输入容器与视频/音频裸流输出路径 →「开始解封装」。执行日志在下方实时追加。
3. **音频转码**：输入音频（WAV / MP3 / AAC ADTS / FLAC / Opus / MP4 / MKV 内音轨），选目标编码、输出容器（默认自动：FLAC→flac、Opus→mkv、其余→mp4）、采样率、声道、码率 →「开始转码」。结果日志写明源格式与样本数、目标格式、采样率、声道、码率与输出字节数。需要批量处理时点「加入队列」或「批量添加…」把多个文件加入队列，再点「开始队列」在后台逐个转码：进度条与任务表实时刷新，每行显示等待中/转码中…/完成/失败/已取消；「取消队列」在当前任务完成后停止并跳过剩余任务，「清空队列」用于清理未运行的任务。
4. **MCP API · Z-AgentHub**：默认监听 `127.0.0.1:19931`，Token `mediastudio-demo-token`（可在界面改成自己的，但建议仅本机使用）。点「启动 MCP 服务」→ 状态行显示运行中与请求/工具调用计数；左侧列出 7 个 MCP 工具，右侧是实时请求日志。把该端点与 Token 写进 Z-AgentHub 配置即可让智能体调用，详见第 4 节。

界面要点：

- 单次转码/封装/解封装在按钮回调内同步执行，长任务期间窗口可能短暂无响应；音频批量转码队列在后台线程执行，不阻塞界面并支持取消。
- 主题切换立即生效并作用于两扇窗体的全部可控配色；深色下 `TPageControl` 标签条与 `TMemo` 滚动条由 Win32 原生绘制保持系统色，其它区域全黑（见 `docs/UI_DESIGN.md` 已知限制）。
- 程序不保存任何配置到注册表；关闭主窗口时会自动停止 MCP 服务。

---

## 4. 原生 MCP API 与 Z-AgentHub 接入

### 4.1 启动 MCP 服务

- GUI：第 ④ 页点「启动 MCP 服务」。
- 命令行（无窗口，适合被其它程序托管）：

```powershell
zmediastudio.exe --mcp-http --mcp-host=127.0.0.1 --mcp-port=19921 --mcp-token=my-secret
```

- stdio（给只支持 stdio 的 MCP 宿主）：`zmediastudio.exe --mcp-stdio`。

协议：MCP `2025-06-18`，Streamable HTTP，端点 `POST /mcp`；健康检查 `GET /health`（或 `/healthz`）；`OPTIONS` 返回 204。鉴权：`Authorization: Bearer <token>`（或原始 token 相等），失败返回 401。`notifications/*` 返回 202 空体。支持批量 JSON-RPC 与 `ping`。完整方法表与 7 个工具的参数 schema 见 [`docs/mcp-api.md`](docs/mcp-api.md)。

### 4.2 接入 Z-AgentHub

步骤只有两步：

1. 启动 Z-MediaStudio 的 MCP 服务（19931 或 19921 端口均可，记下端口与 Token）。
2. 把下面这段加入 Z-AgentHub 配置的 `sources.mcp_servers`（示例配置见 [`integrations/z-agenthub/z_agenthub.zmediastudio.json`](integrations/z-agenthub/z_agenthub.zmediastudio.json)，说明见 [`integrations/z-agenthub/README.md`](integrations/z-agenthub/README.md)）：

```json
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
```

接入后 Z-AgentHub 会把 7 个工具注册为 `mcp__zmediastudio__mediakit_*`，智能体即可用自然语言让 Z-MediaStudio 探测文件、封装、解封装、转码或生成样片。

注意：Z-AgentHub 对 `risk=write` 的服务默认只允许在工作区内写文件；如需让智能体写工作区外路径，请在 Z-AgentHub 配置里显式打开 `security.allow_outside_workspace` 并完成二次确认。

### 4.3 一条命令验证联调

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\test-mcp-agenthub.ps1 -ExePath <zmediastudio.exe 的本地副本> -AgentHubDir <Z-AgentHub 目录>
```

脚本会自己起 Z-MediaStudio MCP 服务与 Z-AgentHub，逐项断言 23 个检查点（鉴权、initialize、tools/list、畸形 JSON、stdio、经 Hub 调工具等），最新一次真实输出见 [`docs/verification_e2e_agenthub_raw.txt`](docs/verification_e2e_agenthub_raw.txt)。

### 4.4 真实智能体调用演示

[`scripts/demo-agent-call.ps1`](scripts/demo-agent-call.ps1) 用本机 OpenAI 兼容模型驱动 Z-AgentHub 智能体，自动发现并调用 `mediakit_generate_demo` 与 `mediakit_probe` 生成并探测 MP4 样片；本次实测任务 `succeeded`（2 次工具调用、2 轨结果一致）。拓扑、结果与复现命令见 [`docs/agent_demo.md`](docs/agent_demo.md)，已脱敏的完整任务 JSON 见 [`docs/agent_call_demo_raw.txt`](docs/agent_call_demo_raw.txt)。

---

## 5. 命令行（自动化 / 排障）

```
GUI:        zmediastudio.exe [--theme=light|dark] [--demo-shot=<png>] [--shot-tab=0..3] [--ui-smoke]
CLI modes:
  --help | --version
  --smoke
  --probe=<file>
  --format-center [--filter=<kw>]
  --mux --video=<h264/h265 annexb> --audio=<raw audio> --out=<file> --format=mp4|mkv|flac [--fps=30/1] [--audio-codec=auto]
  --demux --in=<container> [--out-video=<annexb>] [--out-audio=<raw>]
  --transcode --in=<audio> --out=<file> --codec=mp3|aac|flac|opus [--container=auto] [--rate=N] [--channels=N] [--bitrate=N]
  --gen-demo --out=<file> [--format=mp4] [--vcodec=h264|h265|none] [--acodec=aac|mp3|flac|opus|none] [--width=160] [--height=120] [--frames=30] [--fps=30] [--qparam=28]
  --mcp-http [--mcp-host=127.0.0.1] [--mcp-port=19921] [--mcp-token=<token>] [--run-ms=0]
  --mcp-stdio
```

---

## 6. 验证与质量

| 验证 | 断言数 | 结果 | 原始输出 |
|------|--------|------|----------|
| CLI / 引擎冒烟 | 21 | 21 / 21 PASS | `verification_smoke_raw.txt` |
| 界面冒烟（真实界面 + MCP） | 15 | 15 / 15 PASS | `verification_ui_smoke_raw.txt` |
| MCP + Z-AgentHub 端到端 | 23 | 23 / 23 PASS | `verification_e2e_agenthub_raw.txt` |
| 真实智能体调用演示 | 2 工具调用 | succeeded | `agent_call_demo_raw.txt` |

原始输出均位于 `docs/` 目录；复现步骤见 [`docs/verification.md`](docs/verification.md)。

说明与复现步骤见 [`docs/verification.md`](docs/verification.md)。

---

## 7. 架构

```
           ┌──────────────────────────── Z-MediaStudio.exe（单文件 Win64）────────────────────────────┐
           │                                                                                          │
  人类 ───▶│  LCL 界面（MediaKitStudio.Main/About .lfm+.pas）    CLI（--probe / --mux / --transcode …）│
           │            │                                                   │                         │
           │            └──────────────┬────────────────────────────────────┘                         │
           │                           ▼                                                              │
           │             MediaKitStudio.Core（探测 / 封装 / 解封装 / 直编 / FormatCenter 封装）          │
           │                           │                                                              │
           │             MediaKitStudio.Audio（MP3/AAC/FLAC/Opus 纯 Pascal 转码管线）                  │
           │                           │                                                              │
           │                           ▼                                                              │
           │             mediakit/ + dep/（Z-MediaKit 引擎 · 纯 Pascal）                                │
           │                                                                                          │
  智能体 ─▶│  MediaKitStudio.Mcp（MCP 2025-06-18 · Streamable HTTP + stdio · Bearer 鉴权）              │
（经 Hub） │            │   threads + fphttpserver（非阻塞线程，200ms 空闲超时）                       │
           │            └──────────────▶ 与界面共用同一个 Core（工具 → Core → 引擎）                     │
           └──────────────────────────────────────────────────────────────────────────────────────────┘
```

单元职责、线程模型与数据流见 [`docs/architecture.md`](docs/architecture.md)。

---

## 8. 已知限制

- 仅发布 **Win64** 版本（LCL）。引擎 `mediakit/` 与 `Core/Audio/Mcp/Cli` 单元为纯 Object Pascal，不依赖 Win32 API 的界面无关部分可移植；但界面与 HTTP 服务的线程封装目前只在 Windows 上验证，见 [`PLATFORM_COMPATIBILITY.md`](PLATFORM_COMPATIBILITY.md)。
- 音频声道最多 2 路；目标编码 Opus 固定 48000 Hz；FLAC 容器只接受 FLAC 编码。
- 深色主题下 `TPageControl` 标签条与 `TMemo` 滚动条保持系统浅色（LCL/Win32 原生绘制限制）。
- MCP 服务默认只绑定 `127.0.0.1`，设计上仅面向本机智能体，不提供公网 HTTPS/TLS。
- 不包含 FFmpeg；FFmpeg 适配层不在本工具包装范围内。

---

## 9. 许可

- 本项目以 **GPL-3.0-or-later** 发布，全文见 [`LICENSE`](LICENSE)。
- 引擎与依赖来自 Z-MediaKit，第三方归属见 [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) 与 [`LICENSES/`](LICENSES/README.md)。
- H.264/AVC、H.265/HEVC、AAC、MP3 等标准涉及独立专利许可，GPL 不授予专利许可；商业分发编解码器前请自行评估。