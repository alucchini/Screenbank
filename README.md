<div align="center">

<img src=".github/icon.png" width="128" alt="Screenbank icon">

# Screenbank

**Your own private Mobbin: plug in your iPhone, browse any app, and every screen lands in a searchable library on your Mac.**

![macOS 26+](https://img.shields.io/badge/macOS-26%2B-000000?logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0A84FF)
![Dependencies: 0](https://img.shields.io/badge/dependencies-0-34C759)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)

**English** · [Français](README.fr.md)

</div>

---

Collecting UI references by hand is slow: screenshot, AirDrop, rename, sort, repeat, and half the shots catch a transition halfway. **Screenbank does it for you.** Connect your iPhone with a cable and just use the app you want to study. Screenbank watches the screen live and saves each new, stable screen as a lossless PNG. It skips transitions and duplicates, and files everything into a library you can search and export to your design tools.

Everything runs on your Mac. No account, no cloud, no third-party code.

## Highlights

| | |
|---|---|
| 🎯 **Hands-free capture** | Use your iPhone normally. Each screen that settles is captured once, at native resolution. |
| 🚫 **No transitions, no duplicates** | Animations never count as "stable". Come back to a screen you've seen and it's recognized and skipped. |
| 🗂️ **A library that lives in Finder** | `App › Session › Flow › Screen` as plain folders and PNGs, plus a `session.json`. Delete the database and nothing is lost. |
| 🔎 **Find any screen in seconds** | On-device OCR makes every word on screen searchable. Filter by tag, app, category or date. |
| ✨ **Tag suggestions** | Apple's on-device model suggests the screen type (login, paywall…) and the visible components. One click to accept them. |
| 🫥 **Personal data blurred** | Emails, phone numbers and card numbers can be blurred automatically. The original is always kept. |
| 📤 **Straight to your design tools** | Export a flow as a PNG contact sheet, a PDF, a `.sketch` file (imports into Figma) or JSON. |

## How it works

```mermaid
flowchart LR
    A([iPhone]) --> B[Capture] --> C[Detection] --> D[Processing] --> E[(Library)]
    E <-.-> F[Analysis]
```

1. **Capture.** macOS can expose the screen of a USB-connected iPhone as a camera, the same way QuickTime does. Screenbank turns this on (CoreMediaIO) and reads the stream with AVFoundation at the phone's native resolution, about 60 frames per second.
2. **Detection.** Five times per second, the latest frame is shrunk to 128 px and compared with the previous one. When the screen stays still for 400 ms, it becomes a candidate. Screenbank then compares it with every screen already captured in the session, using a pixel diff and a Vision image fingerprint. If it matches one, it's a duplicate and is skipped. The status bar, the keyboard and any area you draw (a looping animation, a clock) can be ignored. Sensitivity is adjustable: Strict, Normal or Sensitive.
3. **Processing.** The screen is saved as a lossless PNG. During capture, iOS already shows a clean status bar (9:41, full signal), so you can keep it or crop it. The untouched original goes to `.originals/`, so every edit can be undone.
4. **Analysis, in the background.** Vision reads the text on the screen (English and French). Personal data can be blurred in the visible file. Apple's on-device Foundation Models suggests tags using guided generation, so it can only answer with tags from a fixed list and never makes one up. Suggestions wait in a "To review" list.
5. **Library.** The folder is the source of truth. A SwiftData index only powers the UI and search, and it can be rebuilt from the files at any time.

```
Library/
└── Spotify/
    └── 2026-11-05/
        ├── session.json
        ├── Onboarding/
        │   ├── 01.png
        │   └── 02 Pick artists.png
        └── .originals/Onboarding/01.png
```

## Getting started

**You need:** macOS 26 or later and an iPhone with its cable. Apple Intelligence is optional, for tag suggestions.

### Download

Get the latest `.dmg` from [Releases](https://github.com/alucchini/Screenbank/releases/latest), open it and drag Screenbank into Applications. If macOS says the app can't be checked, open System Settings › Privacy & Security and click **Open Anyway**.

### Build from source

You also need Xcode 27 or later.

```bash
git clone https://github.com/alucchini/Screenbank.git && cd Screenbank
```

```bash
open Screenbank.xcodeproj
```

Run the **Screenbank** scheme (⌘R). It works right away, with local signing and no Apple account.

> **Tip:** with local signing, macOS asks for camera access again after every build. To avoid that, sign with your own team:
> ```bash
> cp Config/Local.xcconfig.example Config/Local.xcconfig
> ```
> then set your team and bundle prefix in `Config/Local.xcconfig` (git ignores this file).

### Your first capture

1. Plug in your iPhone, unlock it, and tap **Trust This Computer**.
2. In Screenbank, switch to Capture mode (⌘2) and allow camera access. To macOS, the iPhone screen is a camera. The live preview appears.
3. Press ⌘R, type the app's name and start the session.
4. Use the app on your iPhone. New screens show up as thumbnails while you go. Press ⇧⌘N when you move on to a new flow (onboarding → settings, for example).
5. Press ⌘. to stop, then ⌘1 to open the library: reorder, rename, split flows, review the suggested tags, search (⌘F) and export (⌘E).

### Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘1 / ⌘2 | Library / Capture mode |
| ⌘R | Start, pause or resume a session |
| ⌘. | Stop the session |
| ⌘↩ | Capture now (even if the screen is moving or already captured) |
| ⌘Z | Move the last capture to the Trash (Capture mode) |
| ⇧⌘N | New flow |
| ⌥⌘K | Ignore the keyboard area |
| ⌥⌘M | Draw an area to ignore |
| ⌘F | Search |
| ⌘E | Export |
| ⌥⌘N | New flow from the selection |

All shortcuts are regular menu items, so you can change them in System Settings › Keyboard › Keyboard Shortcuts › App Shortcuts.

## Privacy

Screenbank runs in the App Sandbox **without network access**: it physically can't send anything anywhere. OCR, blurring and tag suggestions all run on your Mac. Deleting something moves it to the Trash, never straight to permanent deletion.

## Under the hood

A SwiftUI app plus a local Swift package, `ScreenbankKit`. Each module owns one stage of the pipeline and runs in its own `actor`, so the main thread only draws the UI.

| Module | Role |
|---|---|
| `CaptureKit` | iPhone → video frames |
| `DetectionKit` | frames → "new stable screen" |
| `ProcessingKit` | status bar, blurring, PNG |
| `LibraryKit` | folders, `session.json`, SwiftData index |
| `TaggingKit` | OCR, personal data, tags, suggestions, search |
| `ExportKit` | contact sheet, PDF, Sketch, JSON |

Swift 6 with strict concurrency, warnings treated as errors, and **only Apple frameworks**: Vision, Foundation Models, Core Graphics, vImage, SwiftData… The `.sketch` writer even uses its own small ZIP encoder.

Run the tests:

```bash
xcodebuild test -scheme Screenbank -destination 'platform=macOS,arch=arm64'
```

Each feature has its own spec in [`documentation/`](documentation/). Design notes are in [`CONTEXT.md`](CONTEXT.md). Both are in French for now.

## Known limitations

- **The interface is in French only for now.** An English localization would be a very welcome contribution.
- USB only (no Wi-Fi). Built and tested with iPhone; iPad might work but is untested.
- Protected content (DRM video, for example) shows up black and isn't captured.
- If Screenbank quits while streaming, macOS takes about a minute to offer the iPhone again. Unplugging and replugging it is faster.

## Contributing

Issues and pull requests are welcome.

- Everything reaches `main` through a pull request.
- A new feature starts with its spec in [`documentation/`](documentation/) (template: `_modele.md`). With [Claude Code](https://claude.com/claude-code), `/create-feature <what it should do>` walks through spec → code → tests → pull request.
- Tests must pass with zero warnings.
- Commits follow [Conventional Commits](https://www.conventionalcommits.org/) (`feat: …`, `fix: …`).

## License

[MIT](LICENSE)
