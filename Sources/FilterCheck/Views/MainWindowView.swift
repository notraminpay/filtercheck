import AppKit
import SwiftUI

struct MainWindowView: View {
    @Environment(\.colorScheme) private var systemScheme
    @Bindable var viewModel: AppViewModel

    var body: some View {
        let isDark = viewModel.resolveIsDark(systemScheme: systemScheme)
        let palette = FluentPalette.forAppearance(isDark: isDark)

        GeometryReader { geo in
            let isCompact = geo.size.width < 700
            let railWidth: CGFloat = isCompact ? 64 : 228

            HStack(spacing: 0) {
                // Fluent 2 Left Navigation Rail (top 38pt inset leaves room for macOS traffic lights)
                navigationRail(compact: isCompact, palette: palette)
                    .frame(width: railWidth)

                // Fluent 2 Layered Content Frame (topLeading 8pt rounded corner + 1pt card stroke)
                ZStack {
                    UnevenRoundedRectangle(
                        topLeadingRadius: 8,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: 0,
                        style: .continuous
                    )
                    .fill(palette.layerBg)
                    .overlay(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 8,
                            bottomLeadingRadius: 0,
                            bottomTrailingRadius: 0,
                            topTrailingRadius: 0,
                            style: .continuous
                        )
                        .strokeBorder(palette.cardStroke, lineWidth: 1)
                    )
                    .ignoresSafeArea(.all, edges: [.trailing, .bottom])

                    ScrollView(.vertical) {
                        pageContent(compact: isCompact)
                            .padding(.horizontal, 32)
                            .padding(.top, 26)
                            .padding(.bottom, 28)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .scrollIndicators(.automatic)
                }
                .padding(.top, 8)
            }
            .background(NativeMicaBackdrop(isDark: isDark).ignoresSafeArea())
            .background(WindowConfigurator(title: viewModel.activePage.windowTitle, themeMode: viewModel.settings.theme))
            .environment(\.fluent, palette)
            .preferredColorScheme(
                viewModel.settings.theme.caseInsensitiveCompare("Dark") == .orderedSame
                    ? .dark
                    : (viewModel.settings.theme.caseInsensitiveCompare("Light") == .orderedSame ? .light : nil)
            )
            .onAppear {
                viewModel.startInitialChecksIfNeeded()
            }
        }
    }

    @ViewBuilder
    private func navigationRail(compact: Bool, palette: FluentPalette) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Clearance for macOS traffic light buttons
            Spacer().frame(height: 36)

            // Primary Navigation
            VStack(spacing: 3) {
                NavRailButton(
                    page: .overview,
                    isActive: viewModel.activePage == .overview,
                    compact: compact,
                    badge: nil
                ) { viewModel.navigate(to: .overview) }

                NavRailButton(
                    page: .realNet,
                    isActive: viewModel.activePage == .realNet,
                    compact: compact,
                    badge: viewModel.badgeText(for: viewModel.realNetServers)
                ) { viewModel.navigate(to: .realNet) }

                NavRailButton(
                    page: .iranAccess,
                    isActive: viewModel.activePage == .iranAccess,
                    compact: compact,
                    badge: viewModel.badgeText(for: viewModel.iranAccessServers)
                ) { viewModel.navigate(to: .iranAccess) }

                NavRailButton(
                    page: .iranVods,
                    isActive: viewModel.activePage == .iranVods,
                    compact: compact,
                    badge: viewModel.vodsBadgeText
                ) { viewModel.navigate(to: .iranVods) }
            }

            Spacer(minLength: 12)

            // Footer Navigation
            VStack(spacing: 3) {
                Rectangle()
                    .fill(palette.dividerStroke)
                    .frame(height: 1)
                    .padding(.horizontal, 4)
                    .padding(.bottom, 8)

                NavRailButton(
                    page: .speedTest,
                    isActive: viewModel.activePage == .speedTest,
                    compact: compact,
                    badge: nil
                ) { viewModel.navigate(to: .speedTest) }

                NavRailButton(
                    page: .settings,
                    isActive: viewModel.activePage == .settings,
                    compact: compact,
                    badge: nil
                ) { viewModel.navigate(to: .settings) }

                NavRailButton(
                    page: .about,
                    isActive: viewModel.activePage == .about,
                    compact: compact,
                    badge: nil
                ) { viewModel.navigate(to: .about) }
            }
            .padding(.bottom, 10)

            // Brand Footer
            VStack(spacing: 0) {
                Rectangle()
                    .fill(palette.dividerStroke)
                    .frame(height: 1)
                    .padding(.bottom, 10)

                HStack(spacing: 10) {
                    if let icon = AppIconLoader.cachedImage {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 24, height: 24)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    } else {
                        CamelSilhouetteShape()
                            .fill(palette.orange)
                            .frame(width: 22, height: 18)
                    }

                    if !compact {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("FilterCheck")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                            Text("Internet Health Check")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.textTertiary)
                        }
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 2)
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private func pageContent(compact: Bool) -> some View {
        switch viewModel.activePage {
        case .overview:
            OverviewPageView(viewModel: viewModel, compact: compact)
        case .realNet:
            ServerListPageView(viewModel: viewModel, isRealNet: true, compact: compact)
        case .iranAccess:
            ServerListPageView(viewModel: viewModel, isRealNet: false, compact: compact)
        case .iranVods:
            IranVodsPageView(viewModel: viewModel, compact: compact)
        case .speedTest:
            SpeedTestPageView(viewModel: viewModel, compact: compact)
        case .settings:
            SettingsPageView(viewModel: viewModel)
        case .about:
            AboutPageView(viewModel: viewModel)
        }
    }
}

private struct NavRailButton: View {
    @Environment(\.fluent) private var fluent
    let page: NavPage
    let isActive: Bool
    let compact: Bool
    let badge: String?
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 0) {
                // Fluent 2 3pt vertical active indicator pill
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(fluent.accent)
                    .frame(width: 3, height: 16)
                    .opacity(isActive ? 1 : 0)
                    .padding(.leading, 1)
                    .padding(.trailing, 9)

                Image(systemName: page.systemIcon)
                    .font(.system(size: 14, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(isActive ? fluent.accent : fluent.textSecondary)
                    .frame(width: 18, height: 18)

                if !compact {
                    Text(page.title)
                        .font(.system(size: 13.5, weight: isActive ? .semibold : .regular))
                        .foregroundStyle(fluent.textPrimary)
                        .lineLimit(1)
                        .padding(.leading, 11)

                    Spacer(minLength: 6)

                    if let badge {
                        Text(badge)
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(fluent.textSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(fluent.subtleHover))
                    }
                }
            }
            .padding(.trailing, compact ? 4 : 10)
            .frame(maxWidth: .infinity, minHeight: 38, maxHeight: 38, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(isActive || isHovered ? fluent.subtleHover : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(page.title)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}
