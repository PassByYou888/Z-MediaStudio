# 真实智能体调用演示（Z-AgentHub → Z-MediaStudio MCP）

本页记录一次**真实智能体**端到端调用：本地大模型作为智能体，由 Z-AgentHub 托管，自动发现并调用 Z-MediaStudio 内置 MCP 工具完成「生成演示样片 → 探测轨道」任务。原始任务 JSON（已脱敏）保存在 [`agent_call_demo_raw.txt`](agent_call_demo_raw.txt)。

## 1. 拓扑与环境

- 模型服务：本机 OpenAI 兼容中转站，模型 `local/qwen3-4b-instruct-2507`（`provider=local`）。
- 智能体中枢：Z-AgentHub `hub_server.py`，调用 `POST /api/chat`（`wait=true`）。
- 能力提供方：`zmediastudio.exe --mcp-http --mcp-host=127.0.0.1 --mcp-port=19951 --mcp-token=…`。
- 工具注册：Hub `sources.mcp_servers` 登记 `zmediastudio`，`/api/tools` 发现并注册 13 个 `mcp__zmediastudio__mediakit_*`（下文的实际调用记录产生于 v1.1 的 7 工具时期，v2 已扩展为 13 工具并保持向前的 tool 名称兼容）。
- 工作区隔离：Hub 工作区指向临时目录，智能体只能在该目录内写文件（`risk=write` 限制）。

## 2. 任务与结果

提示词：请调用 Z-MediaStudio 提供的工具生成一个 64x48、8 帧的 MP4 演示样片 `agent_demo.mp4`，探测它并汇报轨道数。

- Hub 任务：`status=succeeded`，`steps=3`，`model=local/qwen3-4b-instruct-2507`。
- 模型用量：prompt 20,270 / completion 132 / total 20,402 tokens。
- 第 1 步工具：`mcp__zmediastudio__mediakit_generate_demo`（`ok=true`，输出 8,131 字节 MP4）。
- 第 2 步工具：`mcp__zmediastudio__mediakit_probe`（`ok=true`，MP4 轨道解析）。
- 最终回答：已生成 64x48、8 帧 MP4 演示样片，探测结果为 2 轨：1 视频轨 + 1 音频轨。

工作区真实产出的 `agent_demo.mp4` 为 8,131 字节，工具返回的轨道参数与最终回答一致。

## 3. 复现

```powershell
pwsh -NoProfile -File scripts\demo-agent-call.ps1 `
  -ExePath <zmediastudio.exe 本地副本> `
  -AgentHubDir <Z-AgentHub 目录> `
  -BackendUrl http://127.0.0.1:19100/v1 `
  -Model local/qwen3-4b-instruct-2507 `
  -RawOut <输出 JSON 路径>
```

脚本会：启动 Z-MediaStudio MCP 服务 → 生成临时 Hub 配置（含 `mcp_servers` 与 `provider=local`）→ 启动 Hub → 校验 `/api/tools` 中 13 个 Z-MediaStudio 工具 → 提交 `/api/chat` → 输出任务状态、工具调用、最终回答与 `agent_demo.mp4` 字节数；若任务未成功或未调用预期工具则以非零退出码失败。运行前提是本机已有支持工具调用的 OpenAI 兼容模型服务与 Z-AgentHub 源码。