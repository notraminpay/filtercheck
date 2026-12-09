<div align="center">

# FilterCheck

**A cross-platform native utility to check website reachability, filtering status, IP cleanliness, and network routes.**

[![Windows v0.3.4](https://img.shields.io/badge/Windows-v0.3.4-0078D6?style=for-the-badge&logo=windows)](https://github.com/notraminpay/filtercheck/releases/download/v0.3.4/FilterCheck-Setup-0.3.4.exe)
[![macOS v0.3.4](https://img.shields.io/badge/macOS-v0.3.4%20(Apple%20Silicon)-005FB8?style=for-the-badge&logo=apple)](https://github.com/notraminpay/filtercheck/releases/download/v0.3.4/FilterCheck-0.3.4-macOS-arm64.dmg)
[![Android v0.2.1 Beta](https://img.shields.io/badge/Android-v0.2.1%20Beta-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://github.com/notraminpay/filtercheck/releases/download/android021beta/FilterCheck-v0.2.1-beta.apk)
[![GitHub Downloads](https://img.shields.io/github/downloads/notraminpay/filtercheck/total?style=for-the-badge&logo=github&label=Downloads)](https://github.com/notraminpay/filtercheck/releases)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg?style=for-the-badge)](LICENSE)

</div>

---

## Downloads

| Platform | Version | Requirements | Direct Download | Release Notes |
| :--- | :---: | :--- | :--- | :--- |
| **Windows (x64)** | `v0.3.4` | Windows 10 / 11 (64-bit) | [![Download Windows](https://img.shields.io/badge/Download-.exe%20(57.6%20MB)-0078D6?style=for-the-badge&logo=windows)](https://github.com/notraminpay/filtercheck/releases/download/v0.3.4/FilterCheck-Setup-0.3.4.exe) | [v0.3.4](https://github.com/notraminpay/filtercheck/releases/tag/v0.3.4) |
| **macOS (Apple Silicon)** | `v0.3.4` | macOS 14.0+ (`arm64`) | [![Download macOS](https://img.shields.io/badge/Download-.dmg%20(2.8%20MB)-005FB8?style=for-the-badge&logo=apple)](https://github.com/notraminpay/filtercheck/releases/download/v0.3.4/FilterCheck-0.3.4-macOS-arm64.dmg) | [v0.3.4](https://github.com/notraminpay/filtercheck/releases/tag/v0.3.4) |
| **Android** | `v0.2.1 Beta` | Android 7.0+ (API 24+) | [![Download Android](https://img.shields.io/badge/Download-.apk%20(11.3%20MB)-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://github.com/notraminpay/filtercheck/releases/download/android021beta/FilterCheck-v0.2.1-beta.apk) | [v0.2.1 Beta](https://github.com/notraminpay/filtercheck/releases/tag/android021beta) |

### Plain Direct Links
- **Windows Installer (`FilterCheck-Setup-0.3.4.exe`)**: https://github.com/notraminpay/filtercheck/releases/download/v0.3.4/FilterCheck-Setup-0.3.4.exe
- **macOS Apple Silicon (`FilterCheck-0.3.4-macOS-arm64.dmg`)**: https://github.com/notraminpay/filtercheck/releases/download/v0.3.4/FilterCheck-0.3.4-macOS-arm64.dmg
- **Android APK (`FilterCheck-v0.2.1-beta.apk`)**: https://github.com/notraminpay/filtercheck/releases/download/android021beta/FilterCheck-v0.2.1-beta.apk
- **All Releases & Older Versions**: https://github.com/notraminpay/filtercheck/releases

---

## Installation Notes

### Windows
1. Download and run [`FilterCheck-Setup-0.3.4.exe`](https://github.com/notraminpay/filtercheck/releases/download/v0.3.4/FilterCheck-Setup-0.3.4.exe).
2. If Windows SmartScreen appears on an unsigned open-source build, click **More info** → **Run anyway**.

### macOS (Apple Silicon)
1. Download [`FilterCheck-0.3.4-macOS-arm64.dmg`](https://github.com/notraminpay/filtercheck/releases/download/v0.3.4/FilterCheck-0.3.4-macOS-arm64.dmg) and drag **FilterCheck.app** into **Applications**.
2. Because this open-source build is **ad-hoc signed**, macOS Gatekeeper may warn on first launch:
   - **Right-click** `FilterCheck.app` in `/Applications` → **Open** → **Open**, **or**
   - Clear the quarantine attribute in Terminal:
     ```bash
     xattr -cr /Applications/FilterCheck.app
     ```

### Android
1. Download [`FilterCheck-v0.2.1-beta.apk`](https://github.com/notraminpay/filtercheck/releases/download/android021beta/FilterCheck-v0.2.1-beta.apk) on your device.
2. Open the `.apk` file and allow **Install unknown apps** for your browser or file manager if prompted.

---

## Features

- **Overview Dashboard**: At-a-glance status indicators, connection health summary, and public IP / location detection.
- **RealNet & IranAccess**: Reachability checks, DNS sinkhole detection, latency sparklines, and up to 3 persistent custom rows *(Windows & macOS)*.
- **Iran VODs**: Website and CDN checks for Filimo, Namava, Filmnet, Aparat, Sheyda, Afarinak, and Telewebion *(Windows & macOS)*.
- **IP Clean & 403 Sanction Detector**: Check how external services and AI platforms treat your current IP/route *(Windows & macOS `v0.3.4`)*.
- **Built-in Speed Test**: Live throughput chart for RealNet and Iran routes *(Windows & macOS)*.
- **Android App & Home Screen Widget**: Overview dashboard, RealNet & IranAccess checks, and configurable home screen widgets *(Android `v0.2.1 Beta`; full desktop feature parity coming in upcoming releases)*.

---

## Building from Source

### Windows (`main` branch)
**Prerequisites**: [.NET 10 SDK](https://dotnet.microsoft.com/download) on Windows 10 or Windows 11.

```powershell
# Run locally
dotnet run

# Publish single-file executable
dotnet publish -c Release -r win-x64 --self-contained true
```

### macOS ([`mac` branch](https://github.com/notraminpay/filtercheck/tree/mac))
Native Swift / SwiftUI / AppKit app for Apple Silicon (`macOS 14+`). See the [`mac` branch README](https://github.com/notraminpay/filtercheck/blob/mac/README.md) for local and GitHub Actions build instructions.

---

## License

This project is licensed under the **GNU General Public License v3.0** — see the [LICENSE](LICENSE) file for details.
