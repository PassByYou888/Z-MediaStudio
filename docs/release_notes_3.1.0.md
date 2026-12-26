# Z-MediaStudio 3.1.0 发布说明（Windows x64 试用包）

在 3.0.0 基础上补齐应用图标与 FFmpeg 随包（Windows x64）：

- **应用图标**：新增品牌图标（圆角蓝底 + 播放三角 + 音轨柱），提供多尺寸 PNG 与 `.ico`（256/128/64/48/32/16），已嵌入 `zmediastudio.exe` 资源（`MAINICON`）并设置为运行时窗口图标；安装包附带 `zmediastudio.ico`。
- **安装包内置 FFmpeg**：`Z-MediaStudio-Setup-3.1.0-win64.zip` 根目录随附 Windows x64 预编译 FFmpeg 3.4.2（`ffmpeg.exe` + `avcodec-57` / `avformat-57` / `avutil-55` / `avfilter-6` / `avdevice-57` / `postproc-54` / `swresample-2` / `swscale-4`），程序启动时自动在 exe 同目录发现，`auto` 回退与 `always` 模式开箱即用，无需再传 `--ffmpeg=`。
- 版本号：`3.1.0`（引擎 Z-MediaKit）。
- 验证：安装后 `--task-smoke`（不带 `--ffmpeg`）6/6 PASS，包含 `auto` 从原生失败自动切到随包 FFmpeg 转码成功。
- FFmpeg 许可证提示：随包 FFmpeg 启用 libx264/libx265（GPL），按 GPL-3.0 分发，源码由 ffmpeg.org 对应版本提供。

## 其他平台状态（如实说明）

当前代码库的界面层是 Windows GDI+ 自绘（`MediaKitStudio.GdiPlus` / `Render`），引擎依赖闭包含 Win64 目标文件，构建机仅安装 Win64 的 FPC 3.2.2 + Lazarus 4.8 工具链。Windows 32 位、Linux x86_64、macOS x86_64、macOS aarch64 尚不能直接产出原生安装程序，需要先完成跨平台移植（渲染后端迁移 + 引擎各平台目标文件 + 各平台编译工具链），详见 `PLATFORM_COMPATIBILITY.md`。