<p align="center">
  <img src="assets/logo.png" width="110" height="110" alt="NotchHub Logo" />
</p>

<h1 align="center">NotchHub</h1>

<p align="center">
  <strong>Turn your MacBook's notch into a fast, native, all-in-one productivity hub.</strong>
</p>

<p align="center">
  <a href="https://github.com/PulseLab-Studio/NotchHub/releases/latest">
    <img src="https://img.shields.io/badge/Download-v1.0.4%20(.dmg)-0A84FF?style=for-the-badge&logo=apple&logoColor=white" alt="Download v1.0.4" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111827?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-100%25%20Native-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift Native" />
  <img src="https://img.shields.io/badge/License-MIT-10B981?style=for-the-badge" alt="MIT License" />
  <a href="https://pulselabstudio.gumroad.com/l/notchhub">
    <img src="https://img.shields.io/badge/Gumroad-Pay%20What%20You%20Want-FF90E8?style=for-the-badge&logo=gumroad&logoColor=black" alt="Download on Gumroad" />
  </a>
  <a href="https://buymeacoffee.com/pulselabstudio">
    <img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?style=for-the-badge&logo=buy-me-a-coffee&logoColor=black" alt="Buy Me a Coffee" />
  </a>
</p>

<p align="center">
  <img src="assets/banner.png" width="100%" alt="NotchHub Banner" />
</p>

Built 100% natively in **Swift & SwiftUI** by **PulseLab Studio** for macOS 14+ (notched and non-notched displays). Zero telemetry, zero subscriptions, 100% offline.

---
## Demo




https://github.com/user-attachments/assets/de77417d-06a4-4dac-a662-471ee702182c




## Screenshots

<table>
  <tr>
    <td align="center" width="50%">
      <img src="assets/shot_depot.png" alt="File Shelf, AirDrop, Compressor & OCR" /><br/>
      <sub><strong>File Shelf, AirDrop, Compressor &amp; Vision OCR</strong></sub>
    </td>
    <td align="center" width="50%">
      <img src="assets/shot_chrono.png" alt="Pomodoro & Scroll-Wheel Timer" /><br/>
      <sub><strong>Pomodoro &amp; Scroll-Wheel Timer</strong></sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img src="assets/shot_settings.png" alt="Modular Settings Window" /><br/>
      <sub><strong>Modular Settings &amp; Compact Media Notch</strong></sub>
    </td>
    <td align="center" width="50%">
      <img src="assets/shot_onboarding.png" alt="4-Step Onboarding" /><br/>
      <sub><strong>4-Step Welcome Guide (EN / FR)</strong></sub>
    </td>
  </tr>
</table>

---

## Features

| Module | What it does |
| --- | --- |
| **Universal Media** | Control Safari, Chrome, Brave, Arc, Edge, **Spotify** & **Apple Music** — site brand detection, animated equalizer, clickable progress bar, loop toggle & playlist drawer. |
| **File Shelf & AirDrop** | Drag & drop files onto the notch to hold them temporarily or send them straight to your iPhone via **AirDrop Express**. |
| **Express Compressor** | Drag & drop Images (HEIC/JPG), PDFs, and Videos (hardware Apple Silicon HEVC) with **3 levels (Light / Balanced / Maximum)** — keeps crisp 1080p resolution while shrinking size by up to 75%. |
| **Format Converter** | Convert **Images ↔ PDF**, **PDF ↔ PNG**, **PDF ↔ DOCX**, and **Videos (HEVC / H.264 / MOV / M4A)** — 100% offline. |
| **Offline Vision OCR** | Drop any image or screenshot to extract text (Apple Vision) directly to your clipboard in under 0.5s. |
| **Smart Clipboard & Screenshots** | Auto-captures copies (`⌘C`) and screenshots (`⌘⇧3`/`⌘⇧4`) into a floating stacked-folder list (dockable Left/Right/Top/Bottom) with centered Hover Preview, Screen-Edge trigger, Custom Global Shortcut, and **Power-User Multi-Select (`⌘+Click`) & Batch Drag-and-Drop** to move multiple screenshots at once. |
| **Pomodoro & Timer** | Scroll directly over minutes or seconds to adjust time with haptic feedback. |
| **Modular Settings & EN/FR** | Dedicated macOS Settings window to toggle any module ON/OFF + automatic English & French UI. |

---

## Installation

### Option 1 — Download Prebuilt `.dmg` (Recommended)
1. Download **`NotchHub-1.0.4.dmg`** from [GitHub Releases](https://github.com/PulseLab-Studio/NotchHub/releases/latest) or via [Gumroad (Pay What You Want — $0+)](https://pulselabstudio.gumroad.com/l/notchhub).
2. Drag **NotchHub** into **Applications**.
3. On first launch (unsigned open-source build), run once in Terminal:
   ```bash
   xattr -cr /Applications/NotchHub.app
   ```
4. Open **NotchHub** and enjoy!

### Option 2 — Build from Source
```bash
git clone https://github.com/PulseLab-Studio/NotchHub.git
cd NotchHub
./build_app.sh
cp -R NotchHub.app /Applications/
open /Applications/NotchHub.app
```

---

## Support

NotchHub is free, open source, and built independently with zero telemetry or subscriptions. If it saves you time every day, you can fuel future updates and new native macOS apps:

<p>
  <a href="https://buymeacoffee.com/pulselabstudio">
    <img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="44" />
  </a>
</p>

---

## License

MIT — see [LICENSE](LICENSE). Built by [PulseLab Studio](https://github.com/PulseLab-Studio).
