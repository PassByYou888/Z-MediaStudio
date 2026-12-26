# Z-MediaStudio 界面设计说明（UI_DESIGN）

本篇记录 Z-MediaStudio 桌面界面遵循的设计规范、窗体与控件清单、主题配色、资源文件结构与已知限制，供后续维护与 Z 系其它 LCL 工具参考。

## 1. 工艺规范

- **窗体成对文件**：界面一律用 Lazarus 窗体设计文件（`.lfm`）+ 代码单元（`.pas`）成对实现，绝不在代码里直接创建控件拼布局。
  - `src/MediaKitStudio.Main.lfm` ↔ `src/MediaKitStudio.Main.pas`（主窗体，1360 × 880）
  - `src/MediaKitStudio.About.lfm` ↔ `src/MediaKitStudio.About.pas`（关于窗口）
- **标题与说明可读**：界面文字全部为中文，正文用 `Font.Height = -13`（约 10pt）、主标题 `-23`（约 17pt）；每个页签、分组框、按钮等关键控件都写了明确的标题与提示标签（如 `LblMuxHint`、`LblAudioHint`、`LblMcpHubHint`）。
- **双主题全亮全黑**：浅色与深色由 `MediaKitStudio.Theme.pas` 的 `GZPalette` 调色板统一驱动，`ApplyTheme` 一次性应用到主窗体与关于窗口。
- **控件样式集中管理**：`StyleMemo` / `StyleEdit` / `StyleCombo` / `StyleGrid` / `StyleStatusBar` / `StyleGroup` / `StylePanel` 七个样式过程统一负责控件在双主题下的底色、文字色与网格线色。
- **不弹中间对话框**：所有操作结果写入页面内的日志框或底部状态栏；只有「关于」是独立小窗口。
- **不联网、不写注册表**：只有点「启动 MCP 服务」或使用 `--mcp-http` 时才监听 `127.0.0.1`。

## 2. 主窗体结构

```
ZMediaStudioMainForm（1360 × 880，ClientWidth/ClientHeight 见 .lfm）
├─ MainMenu：文件(&F) [打开媒体文件并探测… / 生成演示样片并探测 / 退出] · 视图(&V) [切换浅色 / 深色] · 帮助(&H) [关于 Z-MediaStudio]
├─ PanelHeader：LblBrand（"Z-MediaStudio" 强调色）+ LblBrandSub（一句话定位） + BtnToggleTheme（深色模式）+ BtnAbout（关于）
├─ PanelBody（alClient）
│   └─ PageMain（TPageControl，4 个 TTabSheet）
│       ├─ TabProbe   「① 媒体探测」
│       │   ├─ PanelProbeTop：LblProbePath、EditProbePath、BtnBrowseProbe（浏览…）、BtnProbeDemo（演示样片）、BtnProbeRun（开始探测）
│       │   ├─ GridProbeTracks（TStringGrid，列宽 72/104/168/62/72/76/56）
│       │   └─ PanelProbeMemo：LblProbeResultTitle（探测报告）+ MemoProbeResult（TMemo）
│       ├─ TabConvert 「② 封装与解封装」
│       │   ├─ GroupMux（TGroupBox）：EditMuxVideo/Audio/Out、ComboMuxFormat、ComboMuxAudioCodec、EditMuxFps、BtnMuxRun、各「浏览…」按钮、LblMuxHint
│       │   ├─ GroupDemux（TGroupBox）：EditDemuxIn、EditDemuxVOut、EditDemuxAOut、BtnDemuxRun、各「浏览…」按钮
│       │   └─ PanelConvertLog（alBottom）：LblConvertLogTitle（执行日志）+ MemoConvertLog
│       ├─ TabAudio   「③ 音频转码」
│       │   ├─ PanelAudioTop：EditAudioIn、EditAudioOut、ComboAudioCodec、ComboAudioContainer、ComboAudioRate、ComboAudioChannels、ComboAudioBitrate、BtnTranscodeRun、各「浏览…」按钮、LblAudioHint
│       │   ├─ PanelAudioQueue（alTop，252）：GroupAudioQueue（Caption " 批量转码队列 "）含 BtnAudioAddQueue（加入队列）、BtnAudioBatchAdd（批量添加…）、BtnBatchStart（开始队列）、BtnBatchCancel（取消队列）、BtnBatchClear（清空队列）、LblQueueStatus、QueueProgress（TProgressBar，Max=100）、GridQueue（5 列 #/输入文件/输出文件/状态/结果 摘要）
│       │   └─ PanelAudioLog（alClient）：LblAudioLogTitle（转码结果）+ MemoAudioLog
│       └─ TabMcp     「④ MCP API · Z-AgentHub」
│           ├─ PanelMcpTop：EditMcpHost、EditMcpPort、EditMcpToken、BtnMcpToggle（启动/停止 MCP 服务）、LblMcpState（状态：未启动）、LblMcpEndpoint、LblMcpHubHint
│           └─ PanelMcpBody：PanelMcpTools（LblMcpToolsTitle "MCP 工具 · 7 个（tools/list）" + GridMcpTools，列宽 172/432）| PanelMcpLog（LblMcpLogTitle "+ MCP 请求日志" + MemoMcpLog）
├─ StatusBar（底部状态栏）
├─ OpenDialogAny（TOpenDialog）· SaveDialogAny（TSaveDialog）
└─ TimerShot（TTimer，截图/冒烟延时触发）· TimerPoll（TTimer，MCP 状态轮询）
```

关于窗口 `AboutForm`（776 × 648 左右）：`LblAboutTitle`、`LblAboutVersion`（"1.1.0 · Z-MediaKit 引擎 · 原生 MCP API（2025-06-18）· GPL-3.0-or-later"）、`LblAboutDesc`、`LblAboutFeatures`（功能一览）、`LblAboutLinks`（开源地址与引擎）、`BtnAboutClose`。

## 3. 控件清单（本工程实际使用）

| 类别 | 控件 | 用途 |
|---|---|---|
| 容器 | `TForm`/`TPanel`/`TPageControl` 等 | 窗体、页眉、分组、四页签主区域 |
| 菜单 | `TMainMenu`、`TMenuItem` | 文件 / 视图 / 帮助 |
| 输入 | `TEdit`、`TComboBox` | 路径、端口、Token 与编码/格式选择 |
| 动作 | `TButton` | 探测、封装/解封装、转码、队列、MCP、主题 |
| 展示 | `TLabel`/`TStringGrid`/`TMemo` 等 | 提示、轨道/工具/队列表、日志、进度、状态栏 |
| 对话框 | `TOpenDialog`、`TSaveDialog` | 选文件（队列支持多选） |
| 定时 | `TTimer` | 延时截图 / 冒烟 / MCP 状态轮询 |

`TStringGrid` 的使用要点：填充分列内容时先设置 `StrictDelimiter := True; QuoteChar := #0;`，再写 `DelimitedText`，避免 `TStringList.DelimitedText` 在 `StrictDelimiter=False` 时把空格也当分隔符导致列错位（探测页曾因此列错位，已修复）。封装页日志面板 `PanelConvertLog` 的 `Align` 为 `alBottom`，不得改成 `alClient`，否则会盖住上方的 `GroupMux` / `GroupDemux`。

## 4. 调色板（Theme.pas · GZPalette）

| 名称 | 浅色 | 深色 | 说明 |
|------|------|------|------|
| Bg | `#F4F7FB` | `#111827` | 窗体/页面底色 |
| Surface | `#FFFFFF` | `#1F2937` | 卡片/输入面 |
| SurfaceAlt | `#EFF3F9` | `#18212F` | 次级面 |
| Header | `#FFFFFF` | `#18212F` | 页眉 |
| Border | `#D0D7E2` | `#374151` | 边框 |
| Text | `#1F2937` | `#F3F4F6` | 正文 |
| Muted | `#56657A` | `#9CA3AF` | 次要文字 |
| Accent | `#0F6CBD` | `#38BDF8` | 品牌/强调 |
| AccentSoft | `#E6F2FB` | `#0C4A6E` | 强调底 |
| Success | `#15803D` | `#4ADE80` | 成功状态 |
| Warning | `#B45309` | `#FBBF24` | 警告 |
| Danger | `#B91C1C` | `#F87171` | 错误 |
| RowReadyBg / RowReadyText | `#EAF6FF` / `#0B4F6C` | `#123447` / `#E0F2FE` | 就绪行 |
| RowDimBg / RowDimText | `#F1F5F9` / `#64748B` | `#151E2B` / — | 次要行 |
| SelectionBg | `#D6EAF8` | — | 选中行 |
| InputBg | `#FFFFFF` | — | 输入框底 |
| GridLine | `#E2E8F0` | — | 网格线 |
| StatusBg / StatusText | `#FFFFFF` / `#334155` | — | 状态栏 |

颜色字面量一律写成 `ZRGB(R, G, B)`（`Theme.pas` 内定义），不要直接用 `RGB()`（FPC 的 `Graphics.RGB` 返回 `TColorRef` 而非 `TColor`，直接赋值会报未定义或类型错误）。

## 5. 交互与反馈

- **主题切换**：右上角按钮或菜单「视图 → 切换浅色 / 深色」，立即重绘主窗体与关于窗口；按钮文字在「深色模式 / 浅色模式」间切换。
- **探测**：`BtnProbeDemo` 先在临时目录用内置合成器直编 MP4（彩条 + 440Hz），再自动探测；`BtnProbeRun` 探测 `EditProbePath`。轨道表与报告同步刷新。
- **封装 / 解封装 / 转码**：执行前校验必填项并在状态栏提示；失败时把错误原因写进日志框，不抛出未处理异常。
- **批量转码队列**：「加入队列」按当前界面参数追加单个任务，「批量添加…」用多选文件对话框一次追加多条（输出名自动加 `_batch_N` 后缀）；「开始队列」在后台线程逐个调用音频转码并刷新进度条、任务状态与日志；「取消队列」只置取消标志，当前任务完成后跳过剩余等待中任务并标记「已取消」；「清空队列」仅在非运行态可用。关闭窗口时会请求取消并等待线程退出。
- **MCP 服务**：默认值 `127.0.0.1` / `19931` / `mediastudio-demo-token`。启动后按钮变为「停止 MCP 服务」，状态行绿色显示监听地址、请求计数、工具调用计数、错误计数，`TimerPoll` 定时刷新 `LblMcpState` 与请求日志。HTTP 服务运行在独立线程（`TStudioHttpServeThread`），不会阻塞界面；`AcceptIdleTimeout := 200` 保证停止时快速退出。
- **状态栏**：每次操作后显示一行摘要，如「截图已保存：…」「转码完成：…」。

## 6. 截图与自动化验证接口

| 参数 | 作用 |
|------|------|
| `--theme=light / dark` | 启动时选定主题 |
| `--demo-shot=<png> [--shot-tab=0..3]` | 跑演示数据、切页签、截图后退出 |
| `--about-shot=<png>` | 打开关于窗口并截图后退出 |
| `--ui-smoke[=<report.txt>]` | 自动化检查 15 项（页签/日志/MCP/主题/批量队列） |

截图实现（`CaptureControlClient`）：先把窗口置顶（`HWND_TOPMOST`），并 `AttachThreadInput` 到当前前台线程后 `SetForegroundWindow`；然后每 100ms 检查一次「本窗口是前台窗口且屏幕中心点落在本窗口内」，最多重试 20 次，确认后才对客户区做屏幕 `BitBlt`。这样即使有其它常驻置顶窗口（聊天客户端、通知等）遮挡，也不会把别的窗口截进来。曾尝试 `PrintWindow` 与 LCL `PaintTo` 离屏渲染，前者对 LCL 窗体返回空白，后者不绘制 `TPageControl` 子页内容，均已弃用。

截图模式（`--demo-shot`）下演示数据统一放在相对目录 `zms_shot\`（以进程工作目录为根），因此输入框与日志里只出现 `zms_shot\demo.mp4` 这类相对路径，不会把任何本机盘符或用户目录拍进图里；普通运行（非截图模式）仍写入系统临时目录。`10 张截图（`docs/screenshots/`）：`01_probe_light.png`、`02_mux_demux_light.png`、`03_transcode_audio_light.png`、`04_mcp_agenthub_light.png`、`05_probe_dark.png`、`06_mux_demux_dark.png`、`07_transcode_audio_dark.png`、`08_mcp_agenthub_dark.png`、`09_about_light.png`、`10_about_dark.png`。

## 7. 已知限制

- 深色主题下 `TPageControl` 顶部标签条背景与 `TMemo` 右侧/底部滚动条仍显示系统浅色：它们由 Win32 原生控件绘制，LCL 的 `TColor` 无法覆盖；其它区域已全部跟随主题。
- 单次转码/封装/解封装仍在界面线程同步执行，长任务期间窗口短暂无响应；音频批量队列已放入后台线程，可显示进度并取消。
- 无键盘快捷键（除菜单助记符 Alt+F/V/H 外）。

## 8. 重新构建与回归

```powershell
# 编译（Release）
cd <仓库目录>
pmmake pmmake.pms --build --mode=Release

# 运行回归（建议把 exe 复制到本地盘以避开 UNC 限制）
New-Item -ItemType Directory -Force <run-dir> | Out-Null
Copy-Item bin\zmediastudio.exe <run-dir>\zmediastudio.exe -Force
Set-Location <run-dir>
.\zmediastudio.exe --ui-smoke=<run-dir>\ui_smoke.txt
.\zmediastudio.exe --demo-shot=<run-dir>\shots\01_probe_light.png --shot-tab=0 --theme=light
```

注意：只修改 `.lfm` 而不改 `.pas` 时，增量构建可能不会重新嵌入窗体资源，需先触碰同名 `.pas` 的修改时间（或清理后重建）再验证截图。