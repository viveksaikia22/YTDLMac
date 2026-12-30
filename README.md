# YTDLMac

A lightweight, native macOS GUI wrapper around `yt-dlp` and `ffmpeg`, built with SwiftUI and AppKit and compiled directly via Swift Command Line Tools (`swiftc`)—no Xcode required.

YTDLMac downloads video and audio from **YouTube**, **Facebook**, **X/Twitter**, and **Reddit**, with presets geared toward **QuickTime Player** and **Final Cut Pro** ingest workflows.

## Features

- **Multi-site support:** Downloads public links from YouTube (`youtube.com`, `youtu.be`), Facebook (`facebook.com`, `fb.watch`), X/Twitter (`x.com`, `twitter.com`), and Reddit (`reddit.com`, `v.redd.it`).
- **Per-link controls:** Each queued item has its own dropdowns for **Download** (`Video` / `Audio`), **Quality** (`Best`, `UHD 8K`, `HD 4K`, `HQ 2K`, `1080p`, `720p`), **For** (`Mac OS`, `FCP H.264`, `FCP ProRes 422`, `WAV`), and **Save to** (`Downloads`, `YT Downloads`, or `Custom...`).
- **Manual start queue (FIFO):** Links never auto-download when pasted—nothing runs until you click **Download** on a row.
- **Async metadata titles:** Automatically fetches the video title via `yt-dlp` in the background while displaying the URL below it in smaller text.
- **Clipboard & `ytdl://` support:** Automatically reads copied links when activated (or via the **Paste Link** button) and handles custom `ytdl://` URL scheme events.
- **Built-in Finder & Final Cut Pro actions:** Reveal completed files in Finder or send videos straight to Final Cut Pro from the row.
- **Standard macOS Edit menu:** Supports `Cmd+V`, `Cmd+C`, `Cmd+X`, `Cmd+A`, and `Cmd+Q` inside `NSHostingView`.

## Prerequisites

Install the following on macOS (Apple Silicon `/opt/homebrew/bin` or Intel `/usr/local/bin`):

1. **Xcode Command Line Tools** (provides `swiftc`):
   ```bash
   xcode-select --install
   ```
2. **Homebrew** (if not already installed): [https://brew.sh](https://brew.sh)
3. **`yt-dlp` and `ffmpeg`**:
   ```bash
   brew install yt-dlp ffmpeg
   ```
   *(Keep `yt-dlp` up to date when sites change their extractors: `brew upgrade yt-dlp`.)*

## Build & Install

From the project folder (`~/Developer/YTDLMac`):

```bash
./build_app.sh
killall YTDLMac 2>/dev/null || true
rm -rf /Applications/YTDLMac.app
cp -R build/YTDLMac.app /Applications/
open /Applications/YTDLMac.app
```

If `open -a YTDLMac` cannot find the app right after replacing it, register it once with LaunchServices:

```bash
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/YTDLMac.app
```

## How to Use

1. **Add a link**
   - Copy a video URL from YouTube, Facebook, X/Twitter, or Reddit and click the green **Paste Link** button (or switch to YTDLMac to pick it up automatically).
   - Alternatively, paste a URL into the text field with `Cmd+V` and click **Add Link**.
2. **Choose row options**
   - **Download:** `Video` or `Audio`
   - **Quality:** `Best`, `UHD 8K`, `HD 4K`, `HQ 2K`, `1080p`, or `720p` *(falls back to the highest available resolution if a video does not offer the selected cap)*
   - **For:**
     - `Mac OS` — standard MP4 merge
     - `FCP H.264` — prefers H.264 video + AAC audio for native QuickTime Player and Final Cut Pro playback
     - `FCP ProRes 422` — downloads the best source and transcodes via `ffmpeg` to 10-bit ProRes 422 `.mov` with 24-bit / 48 kHz PCM audio
     - `WAV` — extracts uncompressed audio
   - **Save to:** `~/Downloads`, `~/Movies/YT Downloads`, or a custom folder picker (`Custom...`)
3. **Start the download**
   - Click **Download** on the row. Jobs run sequentially in a FIFO queue; click **Cancel** to abort an active or queued item.
4. **Open the output**
   - Once finished, click **Finder** to reveal the file or **Final Cut Pro** to open it for editing.
   - Use **Clear Completed** in the top bar to tidy up finished or cancelled rows.

## Troubleshooting

- **QuickTime says *"This file contains some media which isn't compatible with QuickTime Player"***
  Some YouTube streams use **VP9** or **AV1** video and **Opus** audio inside an `.mp4` container. Use the **FCP H.264** or **FCP ProRes 422** preset, or convert an existing file with `ffmpeg`:
  ```bash
  ffmpeg -y -i input.mp4 -c:v libx264 -profile:v high -pix_fmt yuv420p -movflags +faststart -c:a aac -b:a 256k output_qt.mp4
  ```
- **Facebook / X / Reddit downloads fail**
  Run `brew upgrade yt-dlp` first. Private, group, or login-walled posts are not supported without passing browser cookies.

## Project Structure

- `Sources/MainNoXcode.swift` — `@main` entry point, `NSWindow`, Edit menu (`Cmd+V`), clipboard observer, and `ytdl://` handler
- `Sources/ContentView.swift` — SwiftUI toolbar and per-link row UI
- `Sources/ModelsAndDownloader.swift` — `DownloadJob`, `DownloaderViewModel`, FIFO queue, `yt-dlp`/`ffmpeg` subprocess runner, and async title lookup
- `Sources/LinkDetector.swift` — URL validation and custom scheme parsing for supported domains
- `Sources/OutputActions.swift` — Finder reveal and Final Cut Pro launch helpers
- `build_app.sh` — `swiftc` build, `.app` bundling, and ad-hoc code-signing script
- `Info.plist` — Bundle metadata and `ytdl://` URL scheme registration