# Z-MediaStudio 2.0.0 发布说明

**全能媒体工作台 + 原生 13 工具 MCP + 全新渲染式六页 UI**，基于纯 Pascal 引擎 Z-MediaKit，不捆绑 FFmpeg、不启动外部媒体进程。

## 新增能力

- **视频转码**：H.264 / H.265 视频轨 + AAC / MP3 / FLAC / Opus / 无音频 → MP4 / MKV；QParam 画质 10-40、音频码率可调。
- **本地播放器**：共享原生播放器播放视频与音频，打开 / 播放 / 暂停 / 停止 / 跳转 / 音量 / 状态；UI 与 MCP 共享同一实例。
- **流媒体**：
  - RTMP / RTSP 推流（实时时间轴或尽快发送）
  - 拉流落盘录制（时长上限、完成后预览）
  - 同进程内置 RTMP / RTSP 中继服务（可先推后拉或先拉后推环回）
- **原生 MCP 扩展到 13 工具**：新增 `transcode_video`、`play_open`、`play_control`、`stream_push`、`stream_pull`、`stream_server`；默认 HTTP 端口统一为 `19931`，HTTP 与 stdio 双传输、Bearer 鉴权。
- **全新渲染式 UI**：LCL 最小宿主（.lfm + .pas）承载 GDI+ 自绘主壳；六个页面（总览 / 播放器 / 转换 / 流媒体 / MCP · Agent / 关于），浅色与深色双主题、右侧检查器、底部任务条与状态栏。
- **后台任务**：转码、批量队列、封装解封装、推拉流、演示片在后台线程执行，带进度与取消，界面不阻塞。

## 兼容性

- Win64 单文件：`zmediastudio.exe`；离线安装包 `Z-MediaStudio-Setup-2.0.0-win64.zip`。
- 保留原有 7 个 MCP 工具名与参数；旧配置只需改端口为 19931 并按需使用新工具。
- 许可证：GPL-3.0-or-later。

## 验证摘要

| 项 | 结果 |
|---|---|
| `--smoke` | 32 / 32 PASS |
| `--ui-smoke` | 六页全部 PASS，`mcp_tools=13` |
| 实机截图 | 18 张，深浅主题，程序自身渲染表面导出 |
| 静默安装 | 退出码 0，释放 56 个文件 |
| 安装后 `--smoke` | 32 / 32 PASS |

## 已修复问题（2.0 开发期）

- RTMP 中继 pending player 挂起、推流停止未初始化、MKV `FBegun` 未置位、`SysUtils.DeleteFile` 遮蔽。
- 渲染壳文本参数 eager 求值空指针、检查器键值坐标偏移、顶栏截断、主题字形缺失、总览卡片换行、关于页本机路径、MCP 日志双时间戳。

## 资产

- 绿色版：`zmediastudio.exe`（15,114,752 字节）
- 安装包：`Z-MediaStudio-Setup-2.0.0-win64.zip`
- 校验：`SHA256SUMS.txt`