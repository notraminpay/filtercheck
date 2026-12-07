<div align="center">

# FilterCheck for macOS (Apple Silicon)

**A pure-native Swift & Metal Fluent 2 utility for Apple Silicon (`arm64`) to check website reachability, filtering status, Iran VOD CDNs, and route speeds.**

[![Platform: macOS 14+ Apple Silicon](https://img.shields.io/badge/Platform-macOS%2014%2B%20Apple%20Silicon-005FB8?style=for-the-badge&logo=apple)](#)
[![Swift 5.10 / 6](https://img.shields.io/badge/Pure-Swift%20%2B%20SwiftUI%20%2B%20AppKit-F05138?style=for-the-badge&logo=swift)](#)
[![Zero Dependencies](https://img.shields.io/badge/Dependencies-Zero-0F7B0F?style=for-the-badge)](#)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg?style=for-the-badge)](LICENSE)

</div>

---

## Native Apple Silicon Architecture (Case Study Highlights)

- **Zero Electron / Zero WebView / Zero Third-Party Packages**: Compiled directly to native `arm64-apple-macos` Mach-O machine code with Whole-Module Optimization (`-O`) using exclusively Apple system frameworks (`SwiftUI`, `AppKit`, `Network`, `Foundation`, `Observation`, `Darwin`).
- **Tiny Footprint**: ~2–3 MB `.app` bundle (~1.2 MB compressed `.dmg`), `< 70 ms` cold launch, `~18–26 MB` idle unified memory, and `0.0%` idle CPU.
- **Fluent 2 Design + Native macOS Craft**:
  - Hardware-composited `NSVisualEffectView(.underWindowBackground)` reproducing Windows 11 Mica desktop tinting natively on macOS.
  - Exact Light & Dark Fluent 2 color tokens, responsive `< 700pt` compact sidebar rail, tabular monospaced numerals, and optional **Menu Bar Camel** status indicator (`MenuBarExtra`).
- **Wire-Speed Native Networking**:
  - Non-privileged Darwin `SOCK_DGRAM` + `IPPROTO_ICMP` raw socket ping (no root, no `/sbin/ping` subprocesses) with `Network.framework` (`NWConnection`) TCP:443 fallback.
  - POSIX `getaddrinfo` DNS sinkhole (`10.10.34.*`) detection + `URLSessionTaskMetrics` exact TCP handshake RTT measurement.
  - Zero-copy `URLSessionDataDelegate` parallel speed test (`4×` download / `2×` upload streams) + **120Hz ProMotion Metal `Canvas`** articulated desert camel animation that pauses completely (`0%` CPU/GPU) off-screen.

---

## Building the Installable `.dmg`

### Option 1: Build Locally on an Apple Silicon Mac

**Prerequisites**: macOS 14.0 Sonoma or newer (Apple Silicon `arm64`) with Xcode 15.3+ or Xcode Command Line Tools (`xcode-select --install`).

```bash
chmod +x Scripts/package-dmg.sh
./Scripts/package-dmg.sh
```

This runs `swift test`, builds the stripped `arm64` release executable, generates Retina `AppIcon.icns`, applies ad-hoc Apple Silicon code signing, and outputs:

```text
dist/FilterCheck-0.3.1-macOS-arm64.dmg
```

To run directly during development without packaging:

```bash
swift run
```

### Option 2: Build Automatically in the Cloud via GitHub Actions (No Mac Required)

Push the contents of this `Mac Branch` folder to a `mac` branch (or repository) on GitHub and run the **Build FilterCheck macOS (Apple Silicon)** workflow (`.github/workflows/build-macos-dmg.yml`). GitHub's native `macos-15` Apple Silicon runner will compile, test, sign, and attach `FilterCheck-0.3.1-macOS-arm64.dmg` as a downloadable artifact.

---

## First-Launch Gatekeeper Note (Ad-Hoc Signed Open-Source Build)

Because this open-source build is **ad-hoc signed** (no paid Apple Developer ID notarization yet), macOS Gatekeeper may show a warning on first launch after dragging `FilterCheck.app` into `/Applications`:

1. **Right-click** `FilterCheck.app` in `/Applications` → click **Open** → click **Open** again, **or**
2. Clear the quarantine flag once in Terminal:
   ```bash
   xattr -cr /Applications/FilterCheck.app
   ```

---

## License

Licensed under the **GNU General Public License v3.0** — see [LICENSE](LICENSE) for details.
