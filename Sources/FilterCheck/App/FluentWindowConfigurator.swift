import AppKit
import SwiftUI

/// Hardware-composited NSVisualEffectView reproducing Windows 11 Mica desktop tinting on macOS.
struct NativeMicaBackdrop: NSViewRepresentable {
    let isDark: Bool

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    }
}

/// Bridges the SwiftUI Window to its backing AppKit NSWindow for transparent titlebar,
/// minimum dimensions, dynamic window title, and synchronized light/dark chrome.
struct WindowConfigurator: NSViewRepresentable {
    let title: String
    let themeMode: String

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            applyConfiguration(to: view.window)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            applyConfiguration(to: nsView.window)
        }
    }

    @MainActor
    private func applyConfiguration(to window: NSWindow?) {
        guard let window else { return }

        window.title = title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.styleMask.insert(.fullSizeContentView)
        window.isMovableByWindowBackground = true
        window.minSize = NSSize(width: 580, height: 500)
        window.backgroundColor = .clear
        window.isOpaque = false

        let targetAppearance: NSAppearance?
        switch themeMode.lowercased() {
        case "dark":
            targetAppearance = NSAppearance(named: .darkAqua)
        case "light":
            targetAppearance = NSAppearance(named: .aqua)
        default:
            targetAppearance = nil // Follow macOS System Appearance
        }

        if NSApp.appearance != targetAppearance {
            NSApp.appearance = targetAppearance
        }
        window.appearance = targetAppearance
    }
}
