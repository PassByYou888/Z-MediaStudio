# Z-MediaStudio 3.0.0 发布说明

**多进程全能媒体工作台：重活全部子进程化，LingoFuse 范式跨进程调度（ZIPC 承载），可选 FFmpeg 桥接子进程，按最新 UI 知识库重做七页渲染式界面。**

## 核心变化（v3 架构）

- **媒体任务子进程化**：视频转码、音频转码/批量队列、封装解封装、推流、拉流、演示片生成不再跑在 UI 主进程里，而是由 `zShell`（`Z.ShellRunner`）派生独立 worker 子进程（`zmediastudio.exe --worker-bus --role=engine`）执行，任务结束即回收。
- **LingoFuse over ZIPC 调度**：主进程与 worker 之间通过 `ZIPC` 共享内存消息队列 + LingoFuse RPC 通讯（RPC 名 `lingofuse.call`，队列 `zms_<pid>_<seq>`），主进程只做界面、编排与检查器展示。
- **可选 FFmpeg 桥接**：新增 FFmpeg 策略开关 `off / auto / always`（默认 `auto`），可在顶栏芯片一键切换或命令行 `--ffmpeg-mode=` / `--ffmpeg=` 指定。
  - `off`：只用原生 Z-MediaKit worker 子进程。
  - `auto`：优先原生 worker；原生不支持或失败时自动回退到 FFmpeg。
  - `always`：转码任务直接交给 FFmpeg。
  - FFmpeg 由**专用常驻 worker 子进程**（`--worker-bus --role=ffmpeg`）驱动，经同一条 LingoFuse-over-ZIPC 总线与主进程通讯，只调用命令行 `ffmpeg.exe`；传输失败自动重建 worker 重试一次。FFmpeg 为可选外部后端，不随安装包捆绑。
- **进程总线页面**（第 5 页）：活动 worker / 累计派生 / RPC 调用 / FFmpeg 策略四张统计卡、进程拓扑图（宿主 UI → engine worker / ffmpeg worker）、策略切换与最近 64 条总线轨迹（spawn / rpc / stop）。
- **UI v3 重做**：按 Z 系最新 UI 知识体系重建设计 token（`src/MediaKitStudio.Theme.pas`）：语义配色双主题、实色主按钮（去掉 v2 渐变与发光）、4pt 网格、统一圆角与字号；顶栏新增 FFmpeg 策略芯片与 MCP 状态芯片；导航七页：总览 / 播放器 / 转换 / 流媒体 / 进程总线 / MCP · Agent / 关于。

## 兼容性

- Win64 交付物：`zmediastudio.exe` + `z_ipc_64.dll`（ZIPC 原生桥接，必须与 exe 同目录）；离线安装包 `Z-MediaStudio-Setup-3.0.0-win64.zip`。
- v2 的 13 个 MCP 工具名与参数保持不变，MCP HTTP 端口仍为 `19931`。
- 原命令行（`--smoke` / `--transcode` / `--probe` 等）保留；新增 `--mp-smoke`（多进程总线冒烟）、`--task-smoke`（任务子进程化 + FFmpeg 回退冒烟）、`--ffmpeg-mode=`、`--ffmpeg=`、`--worker-bus`。
- 许可证：GPL-3.0-or-later。

## 验证摘要

| 项 | 结果 |
|---|---|
| `pmmake --build --mode=Release` | build ok：ZMediaStudio |
| `--mp-smoke`（engine 7 + ffmpeg 2） | 9 / 9 PASS |
| `--task-smoke`（含回退与关闭策略） | 6 / 6 PASS |
| `--ui-smoke`（7 页 + 13 工具） | PASS |
| 实机截图 | 深色 6 张 + 浅色 4 张 |

## 已知边界（v3.0）

- 播放器预览解码、内置中继服务、MCP 工具处理函数与部分命令行直通路径仍在主进程内执行；v3.0 子进程化的范围是转码、批量队列、封装解封装、推拉流与演示片生成。其余路径的 worker 化列为后续版本计划。
- FFmpeg 需用户自备（显式 `--ffmpeg=`、环境变量 `ZMS_FFMPEG`、exe 同目录或 PATH），未找到时 `auto` 自动退化为纯原生路径。

## 资产

- 绿色版：`zmediastudio.exe`、`z_ipc_64.dll`
- 安装包：`Z-MediaStudio-Setup-3.0.0-win64.zip`
- 校验：`SHA256SUMS.txt`
- 设计文档：`docs/DESIGN.md`、`docs/v3_MULTIPROCESS_ARCHITECTURE.md`