# NotchBuddy

A lightweight, native macOS notch utility built in pure **Swift (SwiftUI + AppKit)** — zero Electron, zero heavy dependencies, ~14 MB idle RAM, and near-0% idle CPU.

## Features

- **Hyper-Alive Interactive Notch Pets:** Choose from **Cat, Dog, Fish, Bird, Bunny** (or **Off**) with custom colors. Pets roam freely along the notch edge, sprint & wall-bonk with dizzy stars, track/chase/pounce near your cursor (or toggle passive mode), play, eat, and sleep with floating `zZz`.
- **Study Veil (Adjustable Answer Blocker):** Click the `eye.slash.fill` icon in the top bar to spawn a floating, resizable, always-on-top answer blocker over PDFs, browsers, or notes. Hover at its top edge for **Black / White / Blur** styles, an opacity/blur intensity slider, press-and-hold **Quick Peek** (or hold `Option` while hovering), and persistent window size/style/opacity.
- **Drag-and-Drop File Shelf + To PDF, Zip & AirDrop:** Drag files onto the notch to park them in a clean scrollable vertical list with multi-select and native batch drag-out (`Drag (N)`). Includes one-click **To PDF** (via `~/.local/bin/topdf`), **Zip** (via `/usr/bin/ditto`), and a native **AirDrop** button & drop zone.
- **Quick OCR (Screen Text Grabber):** Click `text.viewfinder` to capture any region of your screen and extract text completely offline via Apple's `Vision` framework (`VNRecognizeTextRequest`, `.accurate`), automatically copying it to your clipboard with a brief `"Text Copied"` confirmation.
- **Keep Awake (Caffeine):** Click the coffee cup (`cup.and.saucer.fill`) in the top bar to prevent display sleep using native `IOKit.pwr_mgt` assertions.
- **Quick Notes Scratchpad:** Always-ready multi-line scratchpad with instant auto-save, focus lock while typing (`Esc` or click outside to unfocus), one-click **Copy**, **Clear**, and **Save Note** pinned list.
- **Media Controls & Visualizer:** Displays now-playing info from Apple Music, Spotify, and browser media with Previous / Play-Pause / Next buttons and an animated equalizer visualizer.
- **Clipboard History:** Lightweight `NSPasteboard` watcher storing the last 10 deduplicated text snippets with one-click copy-back.
- **Focus Timer & Live Activities:** Built-in `15m / 25m / 45m` focus timer with a live collapsed countdown pill plus transient charging status badges.
- **System Stats HUD & Interactive RAM Inspector:** Native Mach/IOKit readout for CPU %, RAM (used/total GB), and Battery %. Click the RAM pill for an accurate per-app breakdown (`proc_pid_rusage` / `ri_phys_footprint`) with **Right-Click Quit / Force Quit**.
- **One-Click Camera Mirror:** Horizontally mirrored live webcam preview inside the notch that immediately stops `AVCaptureSession` (turning off the green LED) when closed or collapsed.
- **Volume & Brightness HUD:** Slim progress bar expanding smoothly from the notch when volume or brightness changes.
- **Settings, Launch at Login & Global Hotkey:** Configurable hover delay, Hover / Pinned / Click modes, Full-Screen Hide / Collapsed / Active modes, external monitor fallback, **Launch at Login** (`SMAppService.mainApp`), and **Global Hotkey (`⌥ Space`)** via Carbon `RegisterEventHotKey`.

## Build & Install from Source

Requires macOS 14+ and Swift (Xcode or Command Line Tools):

```bash
git clone https://github.com/ireverend/NotchBuddy.git
cd NotchBuddy
./scripts/package_app.sh && open /Applications/NotchBuddy.app
```

This compiles the Apple Silicon release binary, generates the native `.icns` icon, packages `NotchBuddy.app`, ad-hoc signs it, and installs it to `/Applications/NotchBuddy.app`.

## Sharing the Compiled `.app`

Because NotchBuddy is ad-hoc signed rather than Apple Developer notarized, macOS Gatekeeper may show an "unidentified developer" or "damaged app" prompt when copied to another Mac. Run this once after copying to `/Applications`:

```bash
xattr -cr /Applications/NotchBuddy.app
```

Then launch **NotchBuddy** normally from `/Applications`.
