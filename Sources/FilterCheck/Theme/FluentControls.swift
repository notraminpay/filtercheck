import FilterCheckCore
import SwiftUI

// MARK: - Fluent 2 Button Styles

struct FluentAccentButtonStyle: ButtonStyle {
    @Environment(\.fluent) private var fluent
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var horizontalPadding: CGFloat = 14
    var verticalPadding: CGFloat = 7
    var minHeight: CGFloat = 32

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color = {
            if configuration.isPressed { return fluent.accentPressed }
            if isHovered { return fluent.accentHover }
            return fluent.accent
        }()

        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(fluent.accentText)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .frame(minHeight: minHeight)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(bg))
            .opacity(isEnabled ? 1.0 : 0.58)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}

struct FluentStandardButtonStyle: ButtonStyle {
    @Environment(\.fluent) private var fluent
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var horizontalPadding: CGFloat = 11
    var verticalPadding: CGFloat = 5
    var minHeight: CGFloat = 28

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color = {
            if configuration.isPressed { return fluent.subtlePressed }
            if isHovered { return fluent.cardBgHover }
            return fluent.cardBg
        }()

        configuration.label
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(fluent.textPrimary)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .frame(minHeight: minHeight)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(bg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(fluent.cardStroke, lineWidth: 1)
                    )
            )
            .opacity(isEnabled ? 1.0 : 0.5)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}

struct FluentRowIconButtonStyle: ButtonStyle {
    @Environment(\.fluent) private var fluent
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let bg: Color = {
            if configuration.isPressed { return fluent.subtlePressed }
            if isHovered { return fluent.subtleHover }
            return .clear
        }()

        configuration.label
            .foregroundStyle(isHovered ? fluent.textPrimary : fluent.textSecondary)
            .frame(width: 30, height: 30)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(bg))
            .opacity(isEnabled ? 1.0 : 0.4)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.1), value: isHovered)
    }
}

// MARK: - Fluent 2 Card Container

struct FluentCard<Content: View>: View {
    @Environment(\.fluent) private var fluent

    var cornerRadius: CGFloat = 10
    var padding: EdgeInsets = EdgeInsets(top: 18, leading: 20, bottom: 18, trailing: 20)
    var borderColor: Color? = nil
    var hoverHighlight: Bool = false
    @ViewBuilder let content: () -> Content

    @State private var isHovered = false

    var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(hoverHighlight && isHovered ? fluent.cardBgHover : fluent.cardBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(borderColor ?? fluent.cardStroke, lineWidth: 1)
                    )
            )
            .onHover { hovered in
                if hoverHighlight { isHovered = hovered }
            }
            .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}

// MARK: - Fluent 2 Toggle Switch (42x22 pill matching MainWindow.xaml)

struct FluentToggleSwitch: View {
    @Environment(\.fluent) private var fluent
    @Binding var isOn: Bool
    let label: String

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.24, dampingFraction: 0.8)) {
                isOn.toggle()
            }
        } label: {
            HStack(spacing: 10) {
                ZStack(alignment: isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(isOn ? fluent.accent : .clear)
                        .overlay(
                            Capsule()
                                .strokeBorder(isOn ? fluent.accent : fluent.textTertiary, lineWidth: 1)
                        )
                        .frame(width: 42, height: 22)

                    Circle()
                        .fill(isOn ? fluent.accentText : fluent.textSecondary)
                        .frame(width: 14, height: 14)
                        .padding(.horizontal, 4)
                }

                if !label.isEmpty {
                    Text(label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(fluent.textPrimary)
                        .frame(minWidth: 38, alignment: .leading)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Fluent 2 Text Field

struct FluentTextField: View {
    @Environment(\.fluent) private var fluent
    let placeholder: String
    @Binding var text: String
    var onSubmit: () -> Void = {}
    @FocusState private var isFocused: Bool

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .foregroundStyle(fluent.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(minHeight: 32)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(fluent.cardBg)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(isFocused ? fluent.accent : fluent.cardStroke, lineWidth: 1)
                    )
            )
            .focused($isFocused)
            .onSubmit(onSubmit)
    }
}

// MARK: - Status Indicator (Testing Spinner / Online & Offline Halo Dot)

struct StatusIndicatorView: View {
    @Environment(\.fluent) private var fluent
    let status: ServerStatus
    var compact: Bool = false

    @State private var spinAngle: Double = 0

    var body: some View {
        let boxSize: CGFloat = compact ? 18 : 22
        let haloSize: CGFloat = compact ? 14 : 16
        let dotSize: CGFloat = compact ? 8 : 10
        let spinnerSize: CGFloat = compact ? 13 : 15

        ZStack {
            switch status {
            case .testing:
                ZStack {
                    Circle()
                        .stroke(fluent.testingBg, lineWidth: compact ? 2 : 2.2)
                    Circle()
                        .trim(from: 0, to: 0.28)
                        .stroke(fluent.testing, style: StrokeStyle(lineWidth: compact ? 2 : 2.2, lineCap: .round))
                        .rotationEffect(.degrees(spinAngle))
                }
                .frame(width: spinnerSize, height: spinnerSize)
                .onAppear {
                    spinAngle = 0
                    withAnimation(.linear(duration: 0.85).repeatForever(autoreverses: false)) {
                        spinAngle = 360
                    }
                }
            case .online:
                Circle()
                    .fill(fluent.onlineBg)
                    .frame(width: haloSize, height: haloSize)
                Circle()
                    .fill(fluent.online)
                    .frame(width: dotSize, height: dotSize)
            case .offline:
                Circle()
                    .fill(fluent.offlineBg)
                    .frame(width: haloSize, height: haloSize)
                Circle()
                    .fill(fluent.offline)
                    .frame(width: dotSize, height: dotSize)
            }
        }
        .frame(width: boxSize, height: boxSize)
    }
}

// MARK: - Status Pill & Sparkline Graph

struct StatusPillView: View {
    @Environment(\.fluent) private var fluent
    let status: ServerStatus
    let text: String
    var compact: Bool = false

    var body: some View {
        let (fg, bg): (Color, Color) = {
            switch status {
            case .online: return (fluent.online, fluent.onlineBg)
            case .offline: return (fluent.offline, fluent.offlineBg)
            case .testing: return (fluent.testing, fluent.testingBg)
            }
        }()

        Text(text)
            .font(.system(size: compact ? 11.5 : 12, weight: .semibold))
            .foregroundStyle(fg)
            .frame(minWidth: compact ? 64 : 70)
            .padding(.horizontal, compact ? 9 : 10)
            .padding(.vertical, compact ? 2.5 : 3.5)
            .background(Capsule().fill(bg))
    }
}

struct SparklineView: View {
    @Environment(\.fluent) private var fluent
    let data: SparklineData
    let status: ServerStatus
    let quality: LatencyQuality

    private var strokeColor: Color {
        if status == .offline { return fluent.offline }
        switch quality {
        case .fast: return fluent.online
        case .moderate: return fluent.accent
        case .slow: return fluent.orange
        case .none: return fluent.online
        }
    }

    var body: some View {
        if data.hasHistory {
            ZStack {
                SparklineFillShape(points: data.fillPoints)
                    .fill(strokeColor.opacity(0.16))
                SparklineStrokeShape(points: data.linePoints)
                    .stroke(
                        strokeColor,
                        style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)
                    )
            }
            .frame(width: 64, height: 20)
            .clipped()
            .help(data.tooltip)
        }
    }
}

extension FluentPalette {
    @MainActor
    func pingTextColor(for item: ServerItem) -> Color {
        if item.isOffline || item.isTesting {
            return textSecondary
        }
        switch item.latencyQuality {
        case .fast: return online
        case .moderate: return textPrimary
        case .slow: return orange
        case .none: return textSecondary
        }
    }
}
