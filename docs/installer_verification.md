# 安装程序打包与安装验收记录（v2.0.0）

工具链：ZInstaller2.0 LCL 版本（`zInstaller2LCLBuildTool` 打包器 + `zInstaller2LCL.exe` 安装器，Lazarus 4.8 / FPC 3.2.2 构建）。

## 1. 安装包内容（staging）

安装根目录使用暂存目录 `Temp\stage\Z-MediaStudio\`，包含 57 个文件：

- 根目录：`zmediastudio.exe`（15,114,752 字节）、`README.md`、`README_en.md`、`LICENSE`、`THIRD_PARTY_NOTICES.md`、`PLATFORM_COMPATIBILITY.md`、`llms.txt`
- `docs\`：UI 产品/设计、architecture、mcp-api、verification、installer_verification、release_notes_2.0.0、agent_demo 及 `docs\screenshots\01..18_*.png` 与各验证原始输出
- `integrations\z-agenthub\`：预置配置与说明（13 工具、19931 端口）
- `LICENSES\`：第三方许可全文
- `scripts\`：`test-mcp-agenthub.ps1`、`demo-agent-call.ps1`、`build-release.ps1`

构建脚本：`scripts\build-release.ps1 -Version 2.0.0`，日志 `docs\installer_build_raw.txt`（`RESULT: PASS packages=5 files=57`）。

## 2. 产物

- 安装目录：`dist\Z-MediaStudio-Setup-2.0.0-win64\`，包含 `zInstaller2LCL.exe`、`zInstall2.conf` 与 5 个 `.OX2` 包
- 分发 zip：`dist\Z-MediaStudio-Setup-2.0.0-win64.zip`（解压后直接运行 `zInstaller2LCL.exe`）
- 绿色版：`dist\zmediastudio.exe`（SHA-256 `6b45ea4205d4440ba7dcc79b95fb415d67da20f4a7bb7fddd5169ce3abfc8653`）
- 全部哈希见 `dist\SHA256SUMS.txt`

## 3. 静默安装验收

把 zip 解压到本地临时目录 `<setup-dir>\` 后执行（`--config` 传绝对路径并指定安装器工作目录）：

```powershell
<setup-dir>\zInstaller2LCL.exe --silent --config=<setup-dir>\zInstall2.conf --dest=<install-dir> --log=<install-dir>.log
```

验收结果：

- 安装器退出码 `0`；日志末尾 `安装完成。共释放 57 个文件。` / `RESULT: PASS packages=5 files=57`
- 目标目录共 59 个文件，含 `zmediastudio.exe`、根文档、`docs\`、`integrations\`、`LICENSES\`、`scripts\`、`install.log` 与 `uninstall.bat`
- 安装目录内 `zmediastudio.exe --version` → `Z-MediaStudio 2.0.0（引擎 Z-MediaKit）`
- 安装目录内 `--smoke` → `checks=32 failed=0 RESULT: PASS`
- 安装后的 exe 与 `bin\zmediastudio.exe` SHA-256 一致（`6B45EA42…FC8653`）
- 启动界面、六页渲染、深浅主题与 18 张截图在主机构建中已由 `--ui-smoke` 和 `--demo-shot` 验证

## 4. 用户安装方式

- 图形安装：解压后双击 `zInstaller2LCL.exe`，同目录 `zInstall2.conf` 与 `.OX2` 包自动载入，选择目标目录后点「开始安装」。
- 静默安装：`zInstaller2LCL.exe --silent --config=<setup-dir>\zInstall2.conf --dest=<目录>`。
- 卸载：运行安装目录下的 `uninstall.bat`。

## 5. 备注

- 安装器未做代码签名，SmartScreen 可能提示「未知发布者」，属预期。
- 静默安装需要绝对路径 `--config` 与安装器目录工作目录，否则会提示找不到 `zInstall2.conf`。
