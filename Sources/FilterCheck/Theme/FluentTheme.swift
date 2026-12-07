import AppKit
import SwiftUI

extension Color {
    /// Parses `#RRGGBB` or `#AARRGGBB` hex strings (matching XAML ColorConverter format).
    init(argbHex: String) {
        let hex = argbHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&value)

        let a, r, g, b: UInt64
        switch hex.count {
        case 6:
            (a, r, g, b) = (255, (value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF)
        case 8:
            (a, r, g, b) = ((value >> 24) & 0xFF, (value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }

        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: Double(a) / 255.0
        )
    }
}

/// Exact Fluent 2 Light & Dark semantic color tokens matching FilterCheck.Native (Windows).
struct FluentPalette: Sendable {
    let isDark: Bool

    let layerBg: Color
    let cardBg: Color
    let cardBgHover: Color
    let cardStroke: Color
    let dividerStroke: Color
    let subtleHover: Color
    let subtlePressed: Color

    let textPrimary: Color
    let textSecondary: Color
    let textTertiary: Color

    let accent: Color
    let accentHover: Color
    let accentPressed: Color
    let accentText: Color

    let online: Color
    let onlineBg: Color
    let offline: Color
    let offlineBg: Color
    let orange: Color
    let orangeBg: Color
    let testing: Color
    let testingBg: Color

    static let light = FluentPalette(
        isDark: false,
        layerBg: Color(argbHex: "#B8FFFFFF"),
        cardBg: Color(argbHex: "#D9FFFFFF"),
        cardBgHover: Color(argbHex: "#F5FFFFFF"),
        cardStroke: Color(argbHex: "#12000000"),
        dividerStroke: Color(argbHex: "#14000000"),
        subtleHover: Color(argbHex: "#0A000000"),
        subtlePressed: Color(argbHex: "#12000000"),
        textPrimary: Color(argbHex: "#1A1A1A"),
        textSecondary: Color(argbHex: "#5C5C5C"),
        textTertiary: Color(argbHex: "#767676"),
        accent: Color(argbHex: "#005FB8"),
        accentHover: Color(argbHex: "#196EBF"),
        accentPressed: Color(argbHex: "#327EC7"),
        accentText: Color(argbHex: "#FFFFFF"),
        online: Color(argbHex: "#0F7B0F"),
        onlineBg: Color(argbHex: "#DFF6DD"),
        offline: Color(argbHex: "#C42B1C"),
        offlineBg: Color(argbHex: "#FDE7E9"),
        orange: Color(argbHex: "#D96B00"),
        orangeBg: Color(argbHex: "#FFF0DB"),
        testing: Color(argbHex: "#9D5D00"),
        testingBg: Color(argbHex: "#FFF4CE")
    )

    static let dark = FluentPalette(
        isDark: true,
        layerBg: Color(argbHex: "#732C2C2C"),
        cardBg: Color(argbHex: "#0DFFFFFF"),
        cardBgHover: Color(argbHex: "#16FFFFFF"),
        cardStroke: Color(argbHex: "#14FFFFFF"),
        dividerStroke: Color(argbHex: "#16FFFFFF"),
        subtleHover: Color(argbHex: "#0FFFFFFF"),
        subtlePressed: Color(argbHex: "#0AFFFFFF"),
        textPrimary: Color(argbHex: "#FFFFFF"),
        textSecondary: Color(argbHex: "#C7FFFFFF"),
        textTertiary: Color(argbHex: "#8AFFFFFF"),
        accent: Color(argbHex: "#60CDFF"),
        accentHover: Color(argbHex: "#74D3FF"),
        accentPressed: Color(argbHex: "#4CC2F7"),
        accentText: Color(argbHex: "#001C30"),
        online: Color(argbHex: "#6CCB5F"),
        onlineBg: Color(argbHex: "#296CCB5F"),
        offline: Color(argbHex: "#FF99A4"),
        offlineBg: Color(argbHex: "#29FF99A4"),
        orange: Color(argbHex: "#FFB900"),
        orangeBg: Color(argbHex: "#29FFB900"),
        testing: Color(argbHex: "#FCE100"),
        testingBg: Color(argbHex: "#24FCE100")
    )

    static func forAppearance(isDark: Bool) -> FluentPalette {
        isDark ? .dark : .light
    }
}

private struct FluentPaletteKey: EnvironmentKey {
    static let defaultValue: FluentPalette = .light
}

extension EnvironmentValues {
    var fluent: FluentPalette {
        get { self[FluentPaletteKey.self] }
        set { self[FluentPaletteKey.self] = newValue }
    }
}

enum AppIconLoader {
    @MainActor
    static let cachedImage: NSImage? = {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "png"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        let devPath = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Assets/AppIcon.png")
        if let img = NSImage(contentsOf: devPath) {
            return img
        }
        return NSApp?.applicationIconImage
    }()
}
