# 安装程序打包与安装验收记录

工具链：ZInstaller2.0 LCL 版本（`zInstaller2LCLBuildTool` 打包器 + `zInstaller2LCL.exe` 安装器，Lazarus 4.8 / FPC 3.2.2 构建，见 ZInstaller2.0 仓库 `bin/`）。本页对应 **v1.1.0**（批量转码队列 + 真实智能体演示 + 能力详情页）。

## 1. 安装包内容（staging）

安装根目录使用暂存目录 `Temp\stage\Z-MediaStudio\`，包含 44 个文件：

- 根目录：`zmediastudio.exe`（15,162,880 字节）、`README.md`、`README_en.md`、`LICENSE`、`THIRD_PARTY_NOTICES.md`、`PLATFORM_COMPATIBILITY.md`、`llms.txt`
- `docs\`：UI_DESIGN / architecture / mcp-api / verification / installer_verification / agent_demo 及 `docs\screenshots\01..10_*.png`、各验证原始输出（含 `agent_call_demo_raw.txt`）
- `integrations\z-agenthub\`：预置配置与说明
- `LICENSES\`：第三方许可全文
- `scripts\`：`test-mcp-agenthub.ps1` 与 `demo-agent-call.ps1`

## 2. 打包命令与产物

```powershell
zInstaller2LCLBuildTool --build `
  --source <仓库目录>\Temp\stage\Z-MediaStudio `
  --output <仓库目录>\dist\Z-MediaStudio-Setup-1.1.0-win64 `
  --software 'Z-MediaStudio' --folder '<默认安装目录>' `
  --copy-installers --log <仓库目录>\docs\installer_build_raw.txt
```

默认安装目录由打包参数 `--folder` 指定（安装向导中可修改，示例为系统程序目录下的 Z-MediaStudio 子目录）。原始打包日志：`docs/installer_build_raw.txt`，结果 `RESULT: PASS packages=5 files=44`。产物位于 `dist\Z-MediaStudio-Setup-1.1.0-win64\`：

| 文件 | 大小（字节） | 说明 |
|------|--------------|------|
| `zInstaller2LCL.exe` | 3,430,912 | LCL 安装器（4 套主题） |
| `zInstall2.conf` | 460 | Software / Folder / PackageCount=5 / 各包 MD5 |
| `_root.OX2` | 15,536,307 | 根目录散落文件（exe + 根文档） |
| `docs.OX2` | 537,596 | docs 目录（含 10 张截图与智能体演示记录） |
| `integrations.OX2` | 4,667 | integrations 目录 |
| `LICENSES.OX2` | 45,569 | LICENSES 目录 |
| `scripts.OX2` | 13,046 | scripts 目录（2 个脚本） |

压缩分发 zip：`dist\Z-MediaStudio-Setup-1.1.0-win64.zip`，14,431,952 字节，SHA-256 `97544badbe702c07c784ac30102a094e3f637395a2c910a72ce3858c691140eb`（解压后直接运行 `zInstaller2LCL.exe`）。

## 3. 静默安装验收

把上述产物复制到本地临时目录 `<setup-dir>\`（从网络共享路径直接启动安装器进程会停在启动阶段；发布给用户的是 zip 解压后的本地文件，不受影响），执行（`--config` 建议传绝对路径并指定安装器工作目录）：

```powershell
<setup-dir>\zInstaller2LCL.exe --silent --config=<setup-dir>\zInstall2.conf --dest=<install-dir> --log=<install-dir>.log
```

结果：

- 安装器退出码 `0`；日志末尾 `安装完成。共释放 44 个文件。` / `RESULT: PASS packages=5 files=44`
- 目标目录得到 `zmediastudio.exe`、根文档、`docs\`、`integrations\`、`LICENSES\`、`scripts\`，以及安装器生成的 `install.log` 与 `uninstall.bat`（共 46 个文件）
- 安装目录内 `zmediastudio.exe --version` → `Z-MediaStudio 1.1.0（引擎 Z-MediaKit）`
- 安装目录内 `--smoke` → `checks=21 failed=0 RESULT: PASS`
- 安装目录内 `--ui-smoke` → `failed=0 RESULT: PASS`
- SHA-256：安装后的 exe 与 `bin\zmediastudio.exe` 一致，为 `06279D06A385F89987CF1BBBB0F37B4AD6B9D4506034AB8B7B9B5A56656EC044`

## 4. 用户安装方式

- 图形安装：解压后双击 `zInstaller2LCL.exe`，同目录的 `zInstall2.conf` 与 `.OX2` 包会被自动载入；选择目标目录后点「开始安装」。
- 静默安装：`zInstaller2LCL.exe --silent --config=<setup-dir>\zInstall2.conf --dest=<目录>`。
- 卸载：运行安装目录下的 `uninstall.bat`。

## 5. 备注

- 安装器未做代码签名，SmartScreen 可能提示「未知发布者」，属预期。
- 本页随安装包冻结在打包时刻：包内同一份文档为打包前版本，数值以本页与 `dist\SHA256SUMS.txt` 为准。
- 静默安装首次尝试因工作目录不在安装器目录而报「配置文件不存在：zInstall2.conf」，改为绝对路径 `--config` 并指定工作目录后一次通过。