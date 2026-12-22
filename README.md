# NotchHub

**Turn your MacBook's notch into a fast, native, all-in-one productivity hub.**

Built 100% natively in Swift & SwiftUI for macOS 14+ (Apple Silicon & Intel, notched and non-notched displays). Zero telemetry, zero subscriptions, 100% offline.

## Features

- **Universal Media Controller**: Control playback in Safari, Chrome, Brave, Arc, Edge, **Spotify**, and **Apple Music** — with site brand detection, animated equalizer, clickable progress bar, loop toggle, and expandable playlist drawer.
- **File Shelf & AirDrop Express**: Drag & drop files onto the notch to hold them temporarily or send them straight to your iPhone via AirDrop.
- **Express Compressor & Converter**: Drag & drop to compress Images (HEIC/JPG), PDFs, and Videos (hardware HEVC), or convert **Images ↔ PDF**, **PDF ↔ PNG**, **PDF ↔ DOCX**, and **Videos (HEVC / H.264 / MOV / M4A)**.
- **Offline Vision OCR**: Drop any image or screenshot to extract text (powered by Apple Vision) straight to your clipboard.
- **Smart Clipboard & Screenshots**: Auto-captures copied texts, links, images, and screenshots with a floating stacked-folder list (dockable Left / Right / Top / Bottom), screen-edge trigger, customizable global shortcut, centered Quick Preview on hover, and native Drag & Drop.
- **Pomodoro & Scroll-Wheel Timer**: Adjust minutes and seconds effortlessly by scrolling over the digits with haptic feedback.
- **Modular Settings & Bilingual UI**: Toggle any module ON/OFF from a dedicated macOS Settings window (automatic English & French support).

## Build from Source

```bash
git clone https://github.com/elyeshs/NotchHub.git
cd NotchHub
./build_app.sh
cp -R NotchHub.app /Applications/
open /Applications/NotchHub.app
```

> **macOS Gatekeeper note**: If downloading a prebuilt release from GitHub Releases, run `xattr -cr /Applications/NotchHub.app` once before opening.

## License

MIT — see [LICENSE](LICENSE).
