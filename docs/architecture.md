## 3. 单元职责与分工

- `Main.lfm/.pas`（宿主）：只提供 `TPaintBox`、隐藏 `TEdit`、定时器与打开/保存对话框；接收鼠标/键盘并转发给 Shell。
- `Render.pas`、`GdiPlus.pas`（界面底层）：离屏 GDI+ 位图、抗锯齿文字/圆角/渐变/图表与 PNG 导出。
- `Shell.pas`（主壳）：六页状态机、主题调色板、布局常量、命中区、KV、队列/日志绘制、演示数据准备、UI 冒烟。
- `Core`、`Audio`、`Video`（能力）：探测、格式矩阵、封装解封装、音频转码、视频转码、演示片生成。
- `Playback.pas`（播放）：共享播放器会话，打开媒体、解码视频帧/音频、播放控制、检查器数据。
- `Stream.pas`（流媒体）：RTMP/RTSP 推流、拉流落盘、同进程中继服务启停。
- `Tasks.pas`（并发）：后台长任务线程、进度上报、取消标志与完成事件。
- `Mcp.pas`（入口）：`TStudioMcpCore`（13 工具路由）与 `TStudioMcpHttpServer`（HTTP / stdio）。
- `Cli.pas`（入口）：`--smoke`、探测/转码/流媒体/播放/MCP 服务等 CLI 模式。

界面与 MCP 都不直接写编解码逻辑，只负责把「点击/表单」或「JSON 参数」映射到 Core / Video / Audio / Playback / Stream。