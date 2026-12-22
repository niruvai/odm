<div align="center">

<img src="Resources/AppIcon.png" alt="Namao app icon" width="128" height="128">

# Namao

**Download Manager for macOS** · formerly ODM

Fast multi-connection downloads, a Chrome extension and one-click video downloads — free to use, with its code on GitHub.

[![Latest release](https://img.shields.io/github/v/release/niruvai/namao?label=release&color=2f6bff)](https://github.com/niruvai/namao/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/niruvai/namao/total?color=2f6bff)](https://github.com/niruvai/namao/releases)
[![Build](https://img.shields.io/github/actions/workflow/status/niruvai/namao/release.yml?branch=main&label=build)](https://github.com/niruvai/namao/actions/workflows/release.yml)
[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black?logo=apple)](#requirements)
[![License: free to use, no selling](https://img.shields.io/badge/license-free%20to%20use%2C%20no%20selling-blue)](LICENSE)

[**Download**](https://github.com/niruvai/namao/releases/latest) ·
[Features](#features) ·
[Install](#installation) ·
[Usage](#usage) ·
[FAQ](#troubleshooting) ·
[বাংলায় পড়ুন](README.bn.md)

⭐ **If Namao helps you, please star this repo** — it's how other Mac users find it.

</div>

---

## Why Namao?

Windows users have IDM. On macOS, browsers download each file over a single connection, and a dropped network often means starting over. **Namao** splits every file into parts, downloads them in parallel, and picks up exactly where it stopped — with a native SwiftUI interface that feels at home on the Mac.

### Namao compared

| | **Namao** | Safari / Chrome download | IDM |
|---|:---:|:---:|:---:|
| Runs on macOS | ✅ | ✅ | ❌ Windows only |
| Price | **Free** | Free | Paid |
| Several connections per file | ✅ up to 32 | ❌ one | ✅ |
| Resume after a network drop or restart | ✅ | Sometimes | ✅ |
| Takes over Chrome, Edge and Brave downloads | ✅ | — | ✅ |
| One-click video download (YouTube, Facebook…) | ✅ | ❌ | ✅ |
| Videos open in Premiere Pro / Final Cut (converted to H.264) | ✅ automatic | — | ❌ |
| Progress window with every connection | ✅ | ❌ | ✅ |
| Native Apple Silicon + Intel app | ✅ | ✅ | — |

## Features

| | Feature | Details |
|---|---|---|
| ⚡ | **Multi-connection downloads** | 8 parallel connections per file by default (adjustable 1–32) |
| 🧩 | **Dynamic segmentation** | When a connection finishes early it takes over half of the largest remaining part, so speed holds to the end |
| ⏯️ | **Pause & resume** | Continues after network drops and app restarts; failed parts retry automatically |
| 🪟 | **Progress window** | IDM-style window per download: speed, time left and the progress of every connection |
| 🌐 | **Browser integration** | Chrome, Edge and Brave downloads go to Namao automatically, with cookies and referrer |
| 🎬 | **Video downloads** | Namao button on video pages, with a quality menu up to 1080p or audio only |
| 🗂️ | **Smart folders** | Sorted into Video, Music, Compressed, Programs, Documents and Images |
| 🔄 | **Automatic updates** | New versions install from inside the app in one click |
| 💤 | **Mac-friendly** | Menu-bar icon, Dock badge, and your Mac stays awake while downloading |

## Requirements

- macOS 13 Ventura or later
- Apple Silicon or Intel Mac (universal app)
- About 150 MB of free space for the video download components, installed once on first launch

## Installation

1. Download **[Namao.dmg](https://github.com/niruvai/namao/releases/latest)** from the latest release.
2. Open it and drag **Namao** onto the **Applications** folder in the window.
3. Open Namao. Because Namao is not notarized by Apple, macOS may block the first launch: open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

On first launch, Namao shows a **setup screen** while it installs the components needed for video downloads, with the progress of each one. When it finishes, a **step-by-step guide** helps you connect the Chrome extension.

### Chrome extension

The guide walks you through it, and you can reopen it any time from **Settings → Browser → Open Setup Guide…**

1. Open `chrome://extensions` in Chrome (Edge and Brave work the same way).
2. Turn on **Developer mode** in the top-right corner.
3. Click **Load unpacked** and choose `~/Library/Application Support/ODM/ChromeExtension` — or drag that folder onto the extensions page.

The guide turns green when the extension is connected. After an Namao update, click **↻ Reload** on the Namao extension in `chrome://extensions`.

> **Tip:** In Chrome's **Settings → Downloads**, turn off *“Ask where to save each file before downloading”*.

## Usage

| Task | How |
|---|---|
| Add a download | Press **⌘N** — a copied link is filled in automatically; paste several links, one per line |
| Download from Chrome | Download as usual; Namao takes over |
| Download a video | Click **Namao** under the video, or **Download** on the player, and pick a quality |
| Other video sites | Namao extension icon → **Download video**, or right-click the page → **Download video with Namao** |
| Pause / resume | Toolbar buttons, right-click, or the progress window |
| Pause all / resume all | **⇧⌘P** / **⇧⌘R** |
| Open a finished file | Double-click it, or **Open Folder** in its progress window |
| Settings | **⌘,** |

Files are saved to `~/Downloads/ODM/<category>/`. The download folder, number of connections, parallel downloads and default video quality can be changed in Settings.

> **Please download responsibly.** Only download videos you have the right to save — your own uploads, Creative Commons content, or with the owner's permission — and respect each site's terms of service.

## Updates

Namao checks for a new version at launch and every 6 hours. When one is available, a banner appears at the top of the window — click **Update Now** and Namao installs it and restarts; unfinished downloads continue where they left off. You can also check manually from **Namao → Check for Updates…**

## Troubleshooting

<details>
<summary><b>The setup screen stops or shows an error</b></summary>

Check your internet connection and click **Try Again**. The components are downloaded from GitHub and the FFmpeg build server; a firewall or VPN that blocks them will stop the setup.
</details>

<details>
<summary><b>A video says “Sign in to confirm you're not a bot” or “HTTP 403”</b></summary>

Turn on **Settings → Video → Use my browser sign-in**, then send the video again with the Namao button on the page. The extension passes your sign-in to Namao.
</details>

<details>
<summary><b>There is no Namao button on YouTube</b></summary>

Refresh the page (**⌘R**). If it still doesn't appear, check that the extension is enabled in `chrome://extensions`.
</details>

<details>
<summary><b>The extension says “Namao app is not running”</b></summary>

Open Namao. It keeps running in the menu bar when you close its window.
</details>

<details>
<summary><b>Known limitations</b></summary>

- Servers that don't support byte ranges download over one connection and can't be resumed.
- Some downloads started from a POST form can't be handed to Namao.
- Private and members-only videos can't be downloaded.
- Namao runs on macOS only.
</details>

## Is Namao safe?

- **Scanned by 61 antivirus engines: 0 detections.** [VirusTotal report for Namao.dmg (build 50)](https://www.virustotal.com/gui/file/0374d641b4a7dc1cf8319c408f9b5469d81d4b0d14d380d55a0ddd81deffe8a5).
- **Built in public.** Every release is built from this repository by [GitHub Actions](.github/workflows/release.yml), on GitHub's own machines; anyone can read the build log.
- **Check your download.** Each release lists SHA-256 checksums and includes a `SHA256SUMS.txt` file. In Terminal: `shasum -a 256 ~/Downloads/Namao.dmg` and compare it with the release page.
- **Nothing leaves your Mac** except your downloads, see [Privacy](#privacy).
- macOS asks you to click **Open Anyway** the first time because Namao is not yet notarized by Apple (that needs a paid Apple developer account). It is not a sign of malware.

## Privacy

Namao has no accounts, analytics or tracking. The browser extension talks only to the Namao app on your own Mac (`127.0.0.1`). Website sign-in cookies used for video downloads are stored locally in a private file that only your user account can read. Namao connects to the internet only to download your files, to install and update its video components, and to check GitHub for app updates.

## Building from source

Requires Apple's Command Line Tools (`xcode-select --install`); full Xcode is not needed.

```bash
git clone https://github.com/niruvai/namao.git
cd namao
./build.sh --install    # builds Namao.app and installs it to /Applications
```

Every push to `main` is built by [GitHub Actions](.github/workflows/release.yml) as a universal app and published as a release; the in-app updater installs releases from there.

<details>
<summary><b>Project structure</b></summary>

```
Sources/ODM/
  ODMApp.swift            app entry, menus, local bridge startup
  DownloadEngine.swift    multi-connection engine, dynamic segmentation, retries
  Prober.swift            file size, name and range-support detection
  DownloadManager.swift   download list, queue, persistence, notifications
  YtDlp.swift             video components setup and the video download runner
  VideoPrefetch.swift     fetches video info early so downloads start faster
  ProgressWindow.swift    per-download progress window
  SetupView.swift         first-launch setup screen
  ChromeGuide.swift       Chrome extension setup guide
  Updater.swift           in-app updates from GitHub Releases
  LocalServer.swift       127.0.0.1:9614 bridge for the browser extension
  ContentView.swift       main window
  OtherViews.swift        add dialog, detail panel, settings, menu bar
  Author.swift            About window and credits
  Models.swift            data model
  Support.swift           preferences and helpers
  UIState.swift           window state (no @State, so it builds without Xcode)
ChromeExtension/          browser extension (Manifest V3)
build.sh                  builds, signs and installs Namao.app
```
</details>

## Community

Join the official **[Namao Telegram channel](https://t.me/+LsTZONGm-082MmI1)** for new releases, announcements and help. If you run into a problem, you can ask there too.

## Contributing

Bug reports and ideas are welcome in [Issues](https://github.com/niruvai/namao/issues). Pull requests are welcome too; read the [contributing guide](CONTRIBUTING.md) first. For security problems, please follow the [security policy](SECURITY.md) instead of opening a public issue.

## Acknowledgements

Video downloads are powered by [yt-dlp](https://github.com/yt-dlp/yt-dlp) (Unlicense), [Deno](https://deno.com) (MIT) and [FFmpeg](https://ffmpeg.org) (LGPL/GPL). Namao downloads them separately on first launch; each keeps its own license.

## Author

**Namao is made by [Nirob Islam](https://www.nirobislam.com/en/).**

[Website](https://www.nirobislam.com/) · [Email](mailto:nirob@nirobislam.com) · [Facebook](https://www.facebook.com/mdnurunnabiislamniroob) · [Instagram](https://www.instagram.com/niru_bhai_0/)

## License

**Free to use, not for sale.** You can use Namao for free, at home or at work, read and change the code, and share it for free. Bug reports, ideas and pull requests are welcome. Selling Namao, or anything built mainly on it, is not allowed without written permission from the author: that is copyright infringement and may lead to legal action. See [LICENSE](LICENSE) (MIT + Commons Clause). If you share or fork Namao, keep the copyright notice and author credit. © 2026 Nirob Islam.
