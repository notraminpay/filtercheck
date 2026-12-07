import AppKit
import SwiftUI

struct MenuBarCamelIcon: View {
    let color: CamelHealthColor

    private var tint: Color {
        switch color {
        case .green: return Color(argbHex: "#2BB656")
        case .orange: return Color(argbHex: "#F59E0B")
        case .red: return Color(argbHex: "#EF4444")
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            CamelSilhouetteShape()
                .fill(tint)
                .frame(width: 18, height: 13)
        }
        .accessibilityLabel("FilterCheck Status")
    }
}

struct MenuBarPopoverView: View {
    @Environment(\.colorScheme) private var systemScheme
    @Environment(\.openWindow) private var openWindow
    let viewModel: AppViewModel

    var body: some View {
        let isDark = viewModel.resolveIsDark(systemScheme: systemScheme)
        let palette = FluentPalette.forAppearance(isDark: isDark)

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                CamelSilhouetteShape()
                    .fill(statusColor(viewModel.menuBarHealthColor, palette: palette))
                    .frame(width: 22, height: 16)
                Text("FilterCheck")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.textPrimary)
                Spacer()
                Text("v0.3.4")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.textTertiary)
            }

            Divider()

            VStack(spacing: 8) {
                statusRow(
                    title: "Internet Access",
                    state: viewModel.internetCamel,
                    palette: palette
                )
                statusRow(
                    title: "Real Internet",
                    state: viewModel.realNetCamel,
                    palette: palette
                )
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Public IP")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.textTertiary)
                Text(viewModel.displayedIpText)
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(palette.textPrimary)
                Text(viewModel.ipLocationText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.textSecondary)
                    .lineLimit(1)
            }
            .padding(.top, 2)

            Divider()

            HStack(spacing: 8) {
                Button {
                    Task { await viewModel.checkOverview() }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                        Text(viewModel.isOverviewChecking ? "Checking..." : "Refresh")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(FluentStandardButtonStyle())
                .disabled(viewModel.isOverviewChecking)

                Button {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                } label: {
                    Text("Open App")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(FluentAccentButtonStyle(horizontalPadding: 10, verticalPadding: 5, minHeight: 28))
            }

            Button {
                NSApp.terminate(nil)
            } label: {
                Text("Quit FilterCheck")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .padding(14)
        .frame(width: 264)
        .environment(\.fluent, palette)
    }

    private func statusRow(title: String, state: CamelCardState, palette: FluentPalette) -> some View {
        let fg = statusColor(state.color, palette: palette)
        let bg = statusBg(state.color, palette: palette)

        return HStack {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(palette.textSecondary)
            Spacer()
            Text(state.title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(fg)
                .padding(.horizontal, 9)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(bg))
        }
    }

    private func statusColor(_ color: CamelHealthColor, palette: FluentPalette) -> Color {
        switch color {
        case .green: return palette.online
        case .orange: return palette.orange
        case .red: return palette.offline
        }
    }

    private func statusBg(_ color: CamelHealthColor, palette: FluentPalette) -> Color {
        switch color {
        case .green: return palette.onlineBg
        case .orange: return palette.orangeBg
        case .red: return palette.offlineBg
        }
    }
}
