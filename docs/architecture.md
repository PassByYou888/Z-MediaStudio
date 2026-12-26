# Z-MediaStudio 架构说明

## 1. 定位

Z-MediaStudio 是 Z-MediaKit 的桌面工具扩展，遵守「一个功能实体、两套对外接口」：

- **功能实体**：`mediakit/`（9 个 Z-MediaKit 引擎单元）+ `dep/`（依赖闭包），纯 Pascal，不修改。
- **接口 A · 人类**：LCL 界面（`MediaKitStudio.Main` / `About`）+ 复用同一逻辑的命令行（`Cli.pas`）。
- **接口 B · 智能体**：内置 MCP 服务（`Mcp.pas`），Streamable HTTP + stdio，可被 Z-AgentHub 直接登记。

两条路径都落到 `MediaKitStudio.Core` 与 `MediaKitStudio.Audio`，不存在「界面能做而 MCP 不能做」或相反的割裂。

## 2. 目录结构

```
Z-MediaStudio（仓库根）
├─ src/
│  ├─ zmediastudio.lpr            程序入口：解析命令行，分派到 GUI / CLI / MCP / 冒烟
│  ├─ zmediastudio.lpi            Lazarus 工程（搜索路径 . ; ..\mediakit ; ..\dep）
│  ├─ MediaKitStudio.Theme.pas    双主题调色板与控件样式
│  ├─ MediaKitStudio.ConsoleIO.pas 控制台输出封装（--smoke 等无窗口模式用）
│  ├─ MediaKitStudio.Core.pas     引擎能力封装：探测 / 封装 / 解封装 / 演示样片 / 格式中心
│  ├─ MediaKitStudio.Audio.pas    纯 Pascal 音频转码管线（解码 → PCM → 重采样 → 目标编码 → 入容器）
│  ├─ MediaKitStudio.Mcp.pas      原生 MCP 服务：工具定义、JSON-RPC 分派、HTTP 线程、stdio 循环
│  ├─ MediaKitStudio.Cli.pas      命令行子命令与 --smoke 自检
│  ├─ MediaKitStudio.Batch.pas    音频批量转码队列与后台执行线程
│  ├─ MediaKitStudio.Main.lfm/.pas 主窗体（4 页签）
│  └─ MediaKitStudio.About.lfm/.pas 关于窗口
├─ mediakit/                       Z-MediaKit 引擎（9 单元）
├─ dep/                            Z 系依赖闭包（492 文件）
├─ integrations/z-agenthub/        Z-AgentHub 接入配置示例 + 说明
├─ scripts/test-mcp-agenthub.ps1   端到端联调脚本（23 项）
├─ scripts/demo-agent-call.ps1    真实智能体调用演示脚本
├─ docs/                           设计、架构、API、验证、截图
├─ LICENSES/ + LICENSE + THIRD_PARTY_NOTICES.md
├─ pmmake.pms                      构建描述（pmmake：Release 构建 bin\zmediastudio.exe）
└─ bin/                            构建产物
```

## 3. 单元职责

- **`MediaKitStudio.Core.pas`** — 对 MediaKit 容器 API 的薄封装：`Probe`（格式识别 + MP4/MKV/FLAC 轨道解析）、`MuxRaw`、`Demux`、`GenerateDemo`（`TContainerEncoder` 直编彩条 + 440Hz）、`CollectFormatCenterRows`。输出统一文本报告与结构化轨道信息，供界面、CLI、MCP 三处共用。
- **`MediaKitStudio.Audio.pas`** — 音频转码：读入 WAV / MP3 / AAC ADTS / FLAC / Opus ZPK 或容器音轨 → PCM → 重采样/声道处理 → 编码 MP3/AAC/FLAC/Opus → 封装 MP4/MKV/FLAC。纯 Pascal，不依赖 FFmpeg；Opus 固定 48000 Hz；最多 2 声道。
- **`MediaKitStudio.Mcp.pas`** — `TStudioMcpCore`（协议与工具分派）+ `TStudioMcpHttpServer`（HTTP 服务与线程）。MCP 2025-06-18；`POST /mcp`、`GET /health` 与 `/healthz`、`OPTIONS 204`；Bearer 鉴权；stdio 模式下 stdout 仅输出 JSON-RPC。
- **`MediaKitStudio.Cli.pas`** — 全部命令行子命令（`--help`、`--version`、`--smoke`、`--probe`、`--format-center`、`--mux`、`--demux`、`--transcode`、`--gen-demo`、`--mcp-http`、`--mcp-stdio`）；`--smoke` 自带 21 项断言，经真实回环 HTTP 验证 MCP。
- **`MediaKitStudio.Batch.pas`** — 批量转码队列模型（`TBatchJob` / `TBatchJobArray`）与后台线程 `TBatchTranscodeThread`：逐个调用 `Audio.OpTranscodeAudio`，通过 `Synchronize` 向主窗体回报开始/完成/全部结束事件与进度；支持取消标志（任务边界跳过待处理项）与队列状态文本。
- **`MediaKitStudio.Theme.pas`** — `GZPalette`、`SetZTheme`、全部控件样式函数、`ZRGB`；所有颜色来源唯一。
- **`MediaKitStudio.Main.pas`** — 主窗体事件、MCP 状态轮询、截图与 `--ui-smoke`；只调用 Core / Mcp，不含引擎细节。
- **`MediaKitStudio.About.pas`** — 关于窗口，跟随当前主题（明暗由主窗体传入）。
- **`MediaKitStudio.ConsoleIO.pas`** — 无 GUI 模式的标准输出辅助。

## 4. 线程模型

- **GUI 主线程**：界面事件与 CLI 流程都在主线程同步执行；`TimerPoll` 定时轮询 MCP 状态与日志。批量转码由 `TBatchTranscodeThread` 在后台线程执行，主线程只处理同步回调与界面刷新。
- **队列线程**：`FBatchRunning` 防重入；`RequestCancel` 置位后线程在当前任务结束时停止并跳过剩余任务；窗体销毁前等待线程退出。
- **MCP HTTP 线程**：`TStudioMcpHttpServer.Start` 创建 `TStudioHttpServeThread`（`TThread` 子类），在线程 `Execute` 内 `FServer.Active := True`，使 `TFPHTTPServer` 的阻塞 accept 循环不占用界面线程；`AcceptIdleTimeout := 200`。`Start` 之后用 `ssockets.TInetSocket` 连接探测（最多 100 × 20ms）确认端口就绪再返回。
- **停止**：`ShutdownServer` 先 `FServer.Active := False`，`WaitFor` 线程结束后释放服务器；主窗体关闭时（`FormCloseQuery` / `FormDestroy`）自动调用。
- **stdio 模式**：主线程逐行读取标准输入，剥离可能存在的 UTF-8 BOM（PowerShell 5.1 管道会带 BOM），只把 JSON-RPC 响应写到标准输出，日志走标准错误。
- **工具执行**：`TStudioMcpCore.ExecuteTool` 在 HTTP 线程内同步调用 Core/Audio。同一时刻只处理一个请求（`TFPHTTPServer` 单线程循环），因此不需要额外加锁；`TCriticalSection` 只用于保护日志缓冲与计数。

## 5. 请求流

```
智能体（Z-AgentHub）
   │  POST http://127.0.0.1:19931/mcp   Authorization: Bearer <token>
   ▼
TFPHTTPServer（TStudioHttpServeThread）
   │  OnRequest → HandleRequest
   ├─ 鉴权失败 → 401
   ├─ 路径非 /mcp → 404；方法不支持 → 405
   ├─ 空请求体 → 400 + JSON-RPC -32700
   ├─ notifications/* → 202 空体
   ├─ 批量数组 → 逐条分派后合并返回
   └─ 单条 → HandleJsonText
          ├─ initialize / ping / tools/list / tools/call / resources/list(空)
          ├─ tools/call → ExecTool('mediakit_xxx', args) → Core / Audio
          └─ 结果 { content:[{type:"text",text:...}], isError:false|true }
   ▼
HTTP 200 JSON-RPC 响应 + 写入 MemoMcpLog / 计数器
```

Z-AgentHub 侧：启动时读取 `sources.mcp_servers`，对 `transport=http` 的条目调用 `initialize` + `tools/list`，把 7 个工具注册为 `mcp__<id>__<tool>`（id=`zmediastudio`），并在 `/api/tools` 与自身 `/mcp` 暴露；智能体调用时由 Hub 转发到 Z-MediaStudio 的 `/mcp`。

## 6. 构建

- 构建工具：Pascal Make（`pmmake`，需在 PATH 中），描述文件 `pmmake.pms`，命令 `pmmake pmmake.pms --build --mode=Release`，产物 `bin\zmediastudio.exe`（约 15 MB）。
- 编译器：Lazarus 4.8（lazbuild）+ FPC 3.2.2 x86_64-win64，Release 模式零警告。
- 只改 `.lfm` 时增量构建不会重新嵌入窗体资源，需触碰 `.pas` 修改时间后重建（见 `docs/UI_DESIGN.md` 第 8 节）。
- 安装包：由 ZInstaller2.0 的 LCL Builder 打包（见仓库 Release 产物与 `docs/verification.md` 的安装验收记录）。

## 7. 设计取舍

- **为什么不把界面和 MCP 写成两套实现**：引擎能力多、参数多，两份实现必然漂移；把参数归一化放进 `Core`/`Audio`，界面与 MCP 只做「表单 ↔ 参数」「JSON ↔ 参数」的映射。
- **为什么 HTTP 服务用线程而工具调用不加锁**：`TFPHTTPServer` 在单线程 accept 循环里顺序处理请求，改成后台线程只为不阻塞 UI；顺序模型天然避免重入与并发写日志。
- **为什么 MCP 只绑定本地回环、没有 TLS**：定位是本机智能体的能力出口，由 Z-AgentHub 统一对外；加 TLS 会增加证书管理与部署成本而无实际收益。
- **为什么用 GPL-3.0-or-later**：直接链接 Z-MediaKit（GPL-3.0-or-later）源码，衍生作品必须同许可。