# Z-MediaStudio

> **Z-Family Navigation**: [Capability page](https://zpascal.net/capability/z-mediastudio.html) · [zpascal.net](https://zpascal.net/) · Engine [Z-MediaKit](https://github.com/PassByYou888/Z-MediaKit) · Agent hub [Z-AgentHub](https://github.com/PassByYou888/Z-AgentHub) · Mirror [Gitee](https://gitee.com/passbyyou888/Z-MediaStudio) · [Issues](https://github.com/PassByYou888/Z-MediaStudio/issues)

> English: [README_en.md](README_en.md) | 中文版：[README.md](README.md)

**Z-MediaStudio 2.0 is an all-in-one desktop workbench built on the pure-Pascal native media engine Z-MediaKit.** It wraps video transcoding, audio transcoding with batch queue, raw mux/demux, local video/audio playback, RTMP/RTSP push, pull-and-record, and an in-process relay server into one standalone Windows tool. It also ships a **native 13-tool MCP server** for direct **Z-AgentHub** integration.

One engine, two faces: **a rendered UI for humans and an MCP API for agents** — no FFmpeg, no external media processes.

| Capability | UI | MCP tool |
|---|---|---|
| Video transcode H.264/H.265 | Convert · Video | `mediakit_transcode_video` |
| Audio transcode + queue | Convert · Audio | `mediakit_transcode_audio` |
| Raw mux / demux | Convert · Mux | `mediakit_mux_raw` / `demux` |
| Local playback | Player | `mediakit_play_open` / `play_control` |
| RTMP/RTSP push | Stream · Push | `mediakit_stream_push` |
| Pull and record | Stream · Pull | `mediakit_stream_pull` |
| Built-in relay server | Stream · Server | `mediakit_stream_server` |
| Probe, format center, demo | CLI / Player demo | `probe` / `format_center` / `generate_demo` |

## Highlights

- **Rendered UI rebuilt on the latest Z UI architecture**: LCL host form (`.lfm` + `.pas`) plus a GDI+ self-drawn shell. Six pages: Overview, Player, Convert, Stream, MCP · Agent, About. Light and dark themes, right inspector, bottom task bar, status bar.
- **All-in-one media workbench**: video transcode MP4/MKV, audio batch queue, mux/demux, video and audio playback, RTMP/RTSP push and pull recording, in-process relay server.
- **Native MCP inside the app**: 13 `mediakit_*` tools over Streamable HTTP + Bearer token, default `127.0.0.1:19931`, plus stdio mode.
- **Zero external media dependencies**: pure Pascal codecs, containers, player and streaming stack from Z-MediaKit. No FFmpeg, no child processes.
- **Offline installer**: packaged with ZInstaller2.0, plus a portable single-file `zmediastudio.exe`.
- **License**: GPL-3.0-or-later.

## Screenshots

All screenshots are exported from the app's own render surface via `--demo-shot` flags, not post-composited.

![Overview dark](docs/screenshots/01_overview_dark.png)
![Overview light](docs/screenshots/11_overview_light.png)
![Player dark](docs/screenshots/02_player_dark.png)
![Video transcode dark](docs/screenshots/03_convert_video_dark.png)
![Audio queue dark](docs/screenshots/04_convert_audio_dark.png)
![Audio queue light](docs/screenshots/13_convert_audio_light.png)
![Mux dark](docs/screenshots/05_convert_mux_dark.png)
![Stream push dark](docs/screenshots/06_stream_push_dark.png)
![Stream server dark](docs/screenshots/08_stream_server_dark.png)
![MCP dark](docs/screenshots/09_mcp_dark.png)
![MCP light](docs/screenshots/17_mcp_light.png)
![About dark](docs/screenshots/10_about_dark.png)

Full set: `docs/screenshots/` (18 images, dark + light). UI specs: `docs/UI_PRODUCT_DESIGN.md`, `docs/UI_DESIGN.md`.

## Install / Build

- **Installer**: download `Z-MediaStudio-Setup-2.0.0-win64.zip` from Releases, extract and run the setup.
- **Portable**: run `zmediastudio.exe` directly.
- **Build from source** (Windows, Lazarus 4.x / FPC 3.2.2):

```powershell
pmmake pmmake.pms --build --mode=Release   # output: bin\zmediastudio.exe
```

## MCP and Z-AgentHub

Start the server from the MCP · Agent page (default `127.0.0.1:19931`) or run:

```powershell
zmediastudio.exe --mcp-http --mcp-host=127.0.0.1 --mcp-port=19931 --mcp-token=my-secret
```

Register the endpoint `http://127.0.0.1:19931/mcp` with header `Authorization: Bearer <token>` in Z-AgentHub `sources.mcp_servers`. Your agent then sees 13 `mcp__zmediastudio__mediakit_*` tools. See `docs/mcp-api.md` and `integrations/z-agenthub/`.

## Verification

- `zmediastudio.exe --smoke`: 32 / 32 checks PASS (video transcode H.264+AAC MP4 and H.265+Opus MKV, player decode, RTMP relay, push 45 video / 66 audio, pull 111 samples and probe 2 tracks, MCP 13 tools HTTP loopback).
- `--ui-smoke`: six pages rendered, hit rects registered, MCP 13 tools listed.
- 18 real render-surface screenshots in light and dark themes.
- Details: `docs/verification.md`.

## Limits

- Win64 build only.
- Video transcode decode track capped at 600 s; audio up to 2 channels; MP4 output does not accept FLAC/Opus audio (use MKV).
- Playback is container-timeline based; pull records to a container first, then previews.
- MCP and relay default to loopback / LAN without TLS or public auth.
- No FFmpeg and no external media process.

## Z-Series Tool System and Repository Links

- Base of the tool system: Z-AgentHub (including the Z-AgentHub RAG information support subsystem).
- Tools that depend on Z-AgentHub: Z-AgentHub RAG, Z-AgentChat, ZSearch Studio, zWiki-LF.
- Layering: Z-AgentChat is the top-level application; below it sits ZSearch Studio in the middle; the base is Z-AgentHub (with RAG).
- Retrieval chain: when Z-AgentChat triggers a search, it forwards the request to ZSearch Studio; ZSearch Studio decides by environment whether to search zWiki-LF, and forwards the query to Z-AgentHub RAG at the same time.
- This repository: This repository is one of the tools in the Z-series tool system; it does not sit directly on the Z-AgentChat → ZSearch Studio → zWiki-LF / Z-AgentHub RAG retrieval chain.

### Other Z-series tool repositories

- Z-Studio Desktop: https://github.com/PassByYou888/Z-Studio
- Z-AgentHub (with RAG): https://github.com/PassByYou888/Z-AgentHub
- Z-AgentChat: https://github.com/PassByYou888/Z-AgentChat
- ZSearch Studio: https://github.com/PassByYou888/ZSearch-Studio
- Z.ImLang Studio: https://github.com/PassByYou888/Z-ImLang
- zCaption Studio (zCaption-LF): https://github.com/PassByYou888/zCaption-LF
- zWiki-LF: https://github.com/PassByYou888/zWiki-LF
- zFileTunnel-LF: https://github.com/PassByYou888/zFileTunnel-LF
- Z-Snap: https://github.com/PassByYou888/Z-Snap
- zSDCPP-LF (zSDStudio): https://github.com/PassByYou888/zSDCPP-LF
- zShell (remote execution studio): https://github.com/PassByYou888/zShell

## License

GPL-3.0-or-later. See `LICENSE` and `THIRD_PARTY_NOTICES.md`.