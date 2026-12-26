# Z-MediaStudio

> **Z-Family Open Source Navigation**: This project belongs to the Z-family open-source ecosystem. Capability page [Z-MediaStudio capability](https://zpascal.net/capability/z-mediastudio.html) · Overview & downloads [zpascal.net](https://zpascal.net/) · Engine [Z-MediaKit](https://github.com/PassByYou888/Z-MediaKit) · Agent hub [Z-AgentHub](https://github.com/PassByYou888/Z-AgentHub) · Desktop workbench [Z-Studio](https://zpascal.net/zstudio.html) · GitHub [@PassByYou888](https://github.com/PassByYou888) · Mirror [Gitee](https://gitee.com/passbyyou888/Z-MediaStudio) · [Issues](https://github.com/PassByYou888/Z-MediaStudio/issues)

> English version: [README_en.md](README_en.md) | 中文版：[README.md](README.md)

**Z-MediaStudio is the desktop-tool extension of the pure-Pascal multimedia engine [Z-MediaKit](https://github.com/PassByYou888/Z-MediaKit)**. It wraps the engine's existing container read/write, direct-encode pipeline and format-center capabilities into a standalone desktop application for people, and at the same time embeds a **native MCP server (Streamable HTTP + stdio)** so that **Z-AgentHub** agents can discover and call the very same capabilities.

In one sentence: **there is only one functional entity (the Z-MediaKit engine); it has two faces — a UI for humans and an MCP API for agents.**

| Capability | Human entry | Agent entry |
|---|---|---|
| Media probe (format + tracks) | Tab 1 Media Probe | `mediakit_probe` |
| Raw-stream mux (H.264/H.265 + audio) | Tab 2 Mux & Demux | `mediakit_mux_raw` |
| Container demux (MP4/MKV/FLAC) | Tab 2 Mux & Demux | `mediakit_demux` |
| Audio transcode + batch queue | Tab 3 Audio Transcode | `mediakit_transcode_audio` |
| Format & capability matrix | CLI `--format-center` | `mediakit_format_center` |
| Demo clip direct encode | Menu "Generate demo clip" | `mediakit_generate_demo` |
| Service ping | Tab 4 status line | `mediakit_ping` |

- `src/`: Z-MediaStudio itself — LCL UI (paired `.lfm` + `.pas`), core wrapper, MCP server and CLI (11 units + 2 forms)
- `mediakit/`: 9 engine units copied verbatim from Z-MediaKit (MP4/MKV/FLAC containers, codec scheduling, direct encoder, format center)
- `dep/`: dependency closure copied verbatim from Z-MediaKit (492 files: Z core libs, H.264/H.265, MP3/AAC/FLAC/Opus, MiniAudio, Z.Json, …)
- `integrations/z-agenthub/`: ready-to-use Z-AgentHub integration config
- `scripts/`: end-to-end MCP + Z-AgentHub test script (23 assertions) and real-agent call demo script
- `docs/`: UI design, architecture, MCP API, verification report and 10 real screenshots
- License: **GPL-3.0-or-later** (same as Z-MediaKit; third-party notices in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md))
- Chinese docs: [`README.md`](README.md) · AI-oriented summary: [`llms.txt`](llms.txt) · Platform support: [`PLATFORM_COMPATIBILITY.md`](PLATFORM_COMPATIBILITY.md)

---

## 1. Screenshots

All screenshots are captured by the application itself (`--demo-shot` / `--about-shot` with `--theme=light|dark`).

**Tab 1 · Media Probe (light)** — track grid on the left, full probe report on the right.

![Media probe light](docs/screenshots/01_probe_light.png)

**Tab 2 · Mux & Demux (light)** — raw-stream mux on top, container demux + execution log below.

![Mux & demux light](docs/screenshots/02_mux_demux_light.png)

**Tab 3 · Audio Transcode (light)** — target codec / container / sample rate / channels / bitrate, batch queue panel (job grid, progress bar, start/cancel/clear) and result log.

![Audio transcode light](docs/screenshots/03_transcode_audio_light.png)

**Tab 4 · MCP API & Z-AgentHub (light)** — listen address / port / token, start-stop button, 7 tools and live request log.

![MCP API light](docs/screenshots/04_mcp_agenthub_light.png)

**Dark theme** (whole window dark):

![Probe dark](docs/screenshots/05_probe_dark.png)
![Mux & demux dark](docs/screenshots/06_mux_demux_dark.png)
![Audio transcode dark](docs/screenshots/07_transcode_audio_dark.png)
![MCP API dark](docs/screenshots/08_mcp_agenthub_dark.png)

**About window**:

![About light](docs/screenshots/09_about_light.png)
![About dark](docs/screenshots/10_about_dark.png)

---

## 2. Download & Install

**Option A — installer** (recommended for end users): download the installer from [Releases](https://github.com/PassByYou888/Z-MediaStudio/releases), follow the wizard. The installer is produced with the Z-family installer framework ZInstaller2.0.

**Option B — portable exe**: download `zmediastudio.exe` from Releases and run it. Single native Win64 executable; no FFmpeg, no registry writes, no network access unless you start the MCP server, which binds `127.0.0.1` only.

**Option C — build from source** (Windows + Lazarus 4.x / FPC 3.2.2):

```powershell
cd <repo>
pmmake pmmake.pms --build --mode=Release   # pmmake from Pascal Make must be on PATH
# output: bin\zmediastudio.exe
```

You can also open `src/zmediastudio.lpi` in Lazarus IDE.

---

## 3. Using the Desktop UI

Menu bar: **File** (Open media and probe / Generate demo clip and probe / Exit) · **View** (Toggle light/dark) · **Help** (About). Top-right buttons: "Dark mode", "About". Bottom status bar shows the latest result.

1. **Media Probe** — pick a file, click Start Probe. The track grid lists type, codec, resolution, sample rate, channels, duration; the report pane explains format detection and container details. With no sample at hand, click "Demo clip": the built-in synthesizer directly encodes an MP4 with color bars + 440 Hz tone and probes it.
2. **Mux & Demux** — mux: H.264/H.265 Annex-B video, raw audio, output file, container (MP4/MKV/FLAC), audio codec (auto / MP3 / AAC / FLAC / Opus), frame rate (`30` or `30000/1001`). demux: input container and output paths for video/audio raw streams. The log pane appends every step.
3. **Audio Transcode** — input WAV / MP3 / AAC ADTS / FLAC / Opus / audio track inside MP4/MKV; choose target codec, container (auto: FLAC→flac, Opus→mkv, else→mp4), sample rate, channels, bitrate. The result line reports source samples and target format/rate/channels/bitrate/output bytes. For batches, use "Add to queue" or "Batch add…" then "Start queue": jobs run one by one on a background thread with a live progress bar and per-row status (pending / transcoding / done / failed / cancelled). "Cancel queue" stops after the current job and skips the rest; "Clear queue" removes pending jobs when idle.
4. **MCP API · Z-AgentHub** — default `127.0.0.1:19931`, token `mediastudio-demo-token` (editable, local use only). Click "Start MCP server"; the status line shows request / tool-call counters, the left grid lists the 7 MCP tools, the right pane shows the live request log. Put the endpoint and token into Z-AgentHub's config (section 4) and agents can call it.

Notes:

- Single transcode/mux/demux calls run synchronously inside button handlers, so the window may briefly appear busy on long jobs. The audio batch queue runs on a background thread with progress and cancel support.
- Theme toggle applies to both forms immediately. In dark mode the `TPageControl` tab strip and `TMemo` scrollbars stay system-light because Win32 draws them natively (see `docs/UI_DESIGN.md`).
- Nothing is written to the registry; closing the main form stops the MCP server automatically.

---

## 4. Native MCP API & Z-AgentHub Integration

### 4.1 Start the MCP server

- GUI: Tab 4 → "Start MCP server".
- Headless CLI:

```powershell
zmediastudio.exe --mcp-http --mcp-host=127.0.0.1 --mcp-port=19921 --mcp-token=my-secret
```

- stdio transport: `zmediastudio.exe --mcp-stdio`.

Protocol: MCP `2025-06-18`, Streamable HTTP, endpoint `POST /mcp`; `GET /health` (or `/healthz`); `OPTIONS` → 204. Auth: `Authorization: Bearer <token>` (or raw token), 401 on failure. `notifications/*` → 202 empty. Batched JSON-RPC and `ping` are supported. Full method list and tool schemas: [`docs/mcp-api.md`](docs/mcp-api.md).

### 4.2 Connect Z-AgentHub

1. Start the Z-MediaStudio MCP server (port 19931 or 19921).
2. Add this entry to Z-AgentHub's `sources.mcp_servers` (full example config: [`integrations/z-agenthub/z_agenthub.zmediastudio.json`](integrations/z-agenthub/z_agenthub.zmediastudio.json)):

```json
{
  "id": "zmediastudio",
  "name": "Z-MediaStudio",
  "language": "pascal",
  "transport": "http",
  "url": "http://127.0.0.1:19921/mcp",
  "headers": { "Authorization": "Bearer mediastudio-demo-token" },
  "risk": "write",
  "timeout_s": 90
}
```

Z-AgentHub then registers the 7 tools as `mcp__zmediastudio__mediakit_*`. With `risk=write`, Z-AgentHub refuses writes outside the hub workspace unless `security.allow_outside_workspace` is enabled with explicit confirmation.

### 4.3 One-command verification

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\test-mcp-agenthub.ps1 -ExePath <local copy of zmediastudio.exe> -AgentHubDir <Z-AgentHub dir>
```

The script starts Z-MediaStudio MCP and Z-AgentHub itself and asserts 23 checkpoints. Latest raw output: [`docs/verification_e2e_agenthub_raw.txt`](docs/verification_e2e_agenthub_raw.txt).

### 4.4 Real-agent call demo

[`scripts/demo-agent-call.ps1`](scripts/demo-agent-call.ps1) drives a Z-AgentHub agent backed by an OpenAI-compatible local model; the agent discovers and calls `mediakit_generate_demo` and `mediakit_probe` to create and inspect an MP4 clip. The recorded run finished `succeeded` with 2 tool calls and a consistent 2-track result. Topology, result and reproduction command: [`docs/agent_demo.md`](docs/agent_demo.md); sanitized task JSON: [`docs/agent_call_demo_raw.txt`](docs/agent_call_demo_raw.txt).

---

## 5. Command line

```
GUI:        zmediastudio.exe [--theme=light|dark] [--demo-shot=<png>] [--shot-tab=0..3] [--ui-smoke]
CLI modes:
  --help | --version
  --smoke
  --probe=<file>
  --format-center [--filter=<kw>]
  --mux --video=<h264/h265 annexb> --audio=<raw audio> --out=<file> --format=mp4|mkv|flac [--fps=30/1] [--audio-codec=auto]
  --demux --in=<container> [--out-video=<annexb>] [--out-audio=<raw>]
  --transcode --in=<audio> --out=<file> --codec=mp3|aac|flac|opus [--container=auto] [--rate=N] [--channels=N] [--bitrate=N]
  --gen-demo --out=<file> [--format=mp4] [--vcodec=h264|h265|none] [--acodec=aac|mp3|flac|opus|none] [--width=160] [--height=120] [--frames=30] [--fps=30] [--qparam=28]
  --mcp-http [--mcp-host=127.0.0.1] [--mcp-port=19921] [--mcp-token=<token>] [--run-ms=0]
  --mcp-stdio
```

---

## 6. Verification

| Suite | Assertions | Result | Raw output |
|-------|------------|--------|------------|
| CLI / engine smoke | 21 | 21 / 21 PASS | `verification_smoke_raw.txt` |
| UI smoke (real UI + MCP) | 15 | 15 / 15 PASS | `verification_ui_smoke_raw.txt` |
| MCP + Z-AgentHub end-to-end | 23 | 23 / 23 PASS | `verification_e2e_agenthub_raw.txt` |
| Real-agent call demo | 2 tool calls | succeeded | `agent_call_demo_raw.txt` |

Raw outputs live in `docs/`; reproduction steps: [`docs/verification.md`](docs/verification.md).

Details and reproduction steps: [`docs/verification.md`](docs/verification.md).

---

## 7. Architecture

Engine (`mediakit/` + `dep/`, pure Pascal) is the single source of functionality. `MediaKitStudio.Core` and `MediaKitStudio.Audio` wrap it; the LCL forms and the CLI call Core directly; the embedded MCP server (`MediaKitStudio.Mcp`, threads + fphttpserver) calls the same Core. See [`docs/architecture.md`](docs/architecture.md).

---

## 8. Known limitations

- Only a **Win64** build is published (LCL). The engine and the non-UI units are plain Object Pascal, but the UI and the HTTP thread wrapper are verified on Windows only — see [`PLATFORM_COMPATIBILITY.md`](PLATFORM_COMPATIBILITY.md).
- At most 2 audio channels; Opus target is fixed at 48000 Hz; FLAC container accepts FLAC codec only.
- Dark theme: `TPageControl` tab strip and `TMemo` scrollbars remain system-light (native Win32 drawing).
- MCP server binds `127.0.0.1` only and has no TLS; it is designed for local agents.
- FFmpeg is not included; the optional FFmpeg adapter layer is not wrapped by this tool.

---

## 9. License

- **GPL-3.0-or-later**, full text in [`LICENSE`](LICENSE).
- Engine and dependencies come from Z-MediaKit; third-party attribution in [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) and [`LICENSES/`](LICENSES/README.md).
- H.264/AVC, H.265/HEVC, AAC and MP3 involve separate patent licensing; GPL grants no patent rights.