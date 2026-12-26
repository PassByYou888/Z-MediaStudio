# 安装程序打包与安装验收记录

工具链：ZInstaller2.0 LCL 版本（`zInstaller2LCLBuildTool` 打包器 + `zInstaller2LCL.exe` 安装器，Lazarus 4.8 / FPC 3.2.2 构建，见 ZInstaller2.0 仓库 `bin/`）。

## 1. 安装包内容（staging）

安装根目录使用暂存目录 `Temp\stage\Z-MediaStudio\`，包含 41 个文件：

- 根目录：`zmediastudio.exe`（15,134,720 字节）、`README.md`、`README_en.md`、`LICENSE`、`THIRD_PARTY_NOTICES.md`、`PLATFORM_COMPATIBILITY.md`、`llms.txt`
- `docs\`：UI_DESIGN / architecture / mcp-api / verification / installer_verification 及 `docs\screenshots\01..10_*.png`、各验证原始输出
- `integrations\z-agenthub\`：预置配置与说明
- `LICENSES\`：第三方许可全文
- `scripts\test-mcp-agenthub.ps1`：端到端联调脚本

## 2. 打包命令与产物

```powershell
zInstaller2LCLBuildTool --build `
  --source <仓库目录>\Temp\stage\Z-MediaStudio `
  --output <仓库目录>\dist\Z-MediaStudio-Setup-1.0.0-win64 `
  --software 'Z-MediaStudio' --folder '<默认安装目录>' `
  --copy-installers --log <仓库目录>\docs\installer_build_raw.txt
```

默认安装目录由打包参数 `--folder` 指定（安装向导中可修改，示例为系统程序目录下的 Z-MediaStudio 子目录）。原始打包日志：`docs/installer_build_raw.txt`，结果 `RESULT: PASS packages=5 files=41`。产物位于 `dist\Z-MediaStudio-Setup-1.0.0-win64\`：

| 文件 | 大小（字节） | 说明 |
|------|--------------|------|
| `zInstaller2LCL.exe` | 3,430,912 | LCL 安装器（4 套主题：midnight / aurora / ember / cyber） |
| `zInstall2.conf` | 460 | Software / Folder / PackageCount=5 / 各包 MD5 |
| `_root.OX2` | 15,525,368 | 根目录散落文件（exe + 根文档） |
| `docs.OX2` | 480,159 | docs 目录（含 10 张截图） |
| `integrations.OX2` | 4,667 | integrations 目录 |
| `LICENSES.OX2` | 45,569 | LICENSES 目录 |
| `scripts.OX2` | 8,991 | scripts 目录 |

## 3. 静默安装验收

把上述产物复制到本地临时目录 `<setup-dir>\`（从网络共享路径直接启动安装器进程会停在启动阶段；发布给用户的是 zip 解压后的本地文件，不受影响），执行：

```powershell
<setup-dir>\zInstaller2LCL.exe --silent --config=zInstall2.conf --dest=<install-dir> --log=<install-dir>.log
```

结果：

- 安装器退出码 `0`；日志末尾 `安装完成。共释放 41 个文件。` / `RESULT: PASS packages=5 files=41`
- 目标目录得到 `zmediastudio.exe`、根文档、`docs\`、`integrations\`、`LICENSES\`、`scripts\`，以及安装器生成的 `install.log` 与 `uninstall.bat`（共 43 个文件）
- 安装目录内 `zmediastudio.exe --version` → `Z-MediaStudio 1.0.0（引擎 Z-MediaKit）`
- 安装目录内 `--smoke` → `checks=21 failed=0 RESULT: PASS`
- 安装目录内 `--ui-smoke` → `failed=0 RESULT: PASS`
- SHA-256：安装后的 exe 与 `bin\zmediastudio.exe` 一致，为 `ED1B88AB100B2DF09470C5DAB1E4ED2B51B46C87381479A6771A41E655604342`

## 4. 用户安装方式

- 图形安装：解压后双击 `zInstaller2LCL.exe`，同目录的 `zInstall2.conf` 与 `.OX2` 包会被自动载入；选择目标目录后点「开始安装」。
- 静默安装：`zInstaller2LCL.exe --silent --config=zInstall2.conf --dest=<目录>`。
- 卸载：运行安装目录下的 `uninstall.bat`。

## 5. 备注

- 安装器未做代码签名，SmartScreen 可能提示「未知发布者」，属预期。