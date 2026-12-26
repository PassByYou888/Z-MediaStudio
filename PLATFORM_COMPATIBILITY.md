# PLATFORM_COMPATIBILITY — 平台兼容性

## 1. 结论

| 平台 | 桌面界面（LCL） | 命令行 / MCP 服务 | 状态 |
|------|-----------------|-------------------|------|
| Windows x86_64 | 已构建、已实测（Lazarus 4.8 / FPC 3.2.2，Win64） | 已实测（21 + 10 + 23 项） | **官方发布平台** |
| Windows i386 | 未测试（引擎 `dep/` 含 Win64 SIMD `.obj`，预计不可直接编译） | 同左 | 不支持 |
| Linux x86_64 / aarch64 | 未构建（纯 LCL 界面，仅截图函数为 Win32） | 理论可移植（Core/Audio/Mcp/Cli） | 未验证 |
| macOS | 未构建 | 未验证 | 未验证 |

## 2. 依据

- 引擎 `mediakit/` 与 `dep/` 来自 Z-MediaKit，后者声明为 Delphi / Free Pascal 双兼容，`deps` 中的视频编解码 SIMD 仅提供 Win64 目标文件；在其它平台 Z-MediaKit 以其自身兼容性文档为准。
- 本工具新增单元：`Theme`、`ConsoleIO`、`Core`、`Audio`、`Cli` 为纯 Object Pascal；`Mcp` 仅依赖 `fphttpserver` / `ssockets` / `SyncObjs` / `fpjson`（FPC 跨平台 RTL）；`Main` 的截图函数用 `{$IFDEF MSWINDOWS}` 包裹，HTTP 服务线程跨平台。
- `pmmake.pms` 目前只定义了 Win64 Release/ Debug 构建目标。

## 3. 在 Linux / macOS 上尝试构建

```bash
# 需要 Lazarus 4.x + FPC 3.2.2+（含 fcl-web、fcl-net、fcl-json 包）
lazbuild src/zmediastudio.lpi --bm=Release
```

预期可能遇到的问题：`dep/` 中 Win64 `.obj` 与 `Windows` 单元引用、`Z.MiniAudio` 平台库加载、LCL 字体度量差异导致布局偏移。如要正式支持，需按 Z 系跨平台测试规范在目标平台实机测试并更新本文件。

## 4. 运行环境要求（Win64）

- Windows 10 1903+ / Windows 11 / Windows Server 2019+（x64）
- 无外部运行时依赖：不需要 FFmpeg、不需要 .NET、不需要 VC++ 运行库、不需要 Python
- 可选：Z-AgentHub（Python 3.10+）用于智能体接入；`scripts/test-mcp-agenthub.ps1` 需要 Windows PowerShell 5.1 或 PowerShell 7
- 磁盘：安装约 20 MB；运行时处理文件的空间由业务文件决定
- 网络：程序本身不访问外网；仅当你启动 MCP 服务时监听 `127.0.0.1`（默认 19931 / 19921）