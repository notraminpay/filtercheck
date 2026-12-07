import FilterCheckCore
import SwiftUI

struct AboutPageView: View {
    @Environment(\.fluent) private var fluent
    let viewModel: AppViewModel

    private var updateBannerColor: Color {
        switch viewModel.updateStatusTone {
        case .online: return fluent.online
        case .accent: return fluent.accent
        case .offline: return fluent.offline
        case .neutral: return fluent.textSecondary
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("About")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(fluent.textPrimary)
                .padding(.bottom, 22)

            // Hero Card
            FluentCard(cornerRadius: 10, padding: EdgeInsets(top: 28, leading: 32, bottom: 28, trailing: 32)) {
                VStack(spacing: 0) {
                    if let icon = AppIconLoader.cachedImage {
                        Image(nsImage: icon)
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 104, height: 104)
                            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    } else {
                        CamelSilhouetteShape()
                            .fill(fluent.orange)
                            .frame(width: 84, height: 64)
                    }

                    Text("FilterCheck")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(fluent.textPrimary)
                        .padding(.top, 14)
                        .padding(.bottom, 6)

                    HStack(spacing: 6) {
                        badgePill("Version \(UpdateService.currentVersion)")
                        badgePill("Camel Utilities")
                        badgePill("Apple Silicon")
                    }
                    .padding(.bottom, 16)

                    Text("Like a camel that knows the desert trails, I know the routes across the internet and can tell you the status of the most important ones. Here’s to you staying truly connected—beyond the censorship.🐫")
                        .font(.system(size: 14))
                        .lineSpacing(5)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(fluent.textSecondary)
                        .frame(maxWidth: 540)

                    HStack(spacing: 10) {
                        Button {
                            viewModel.checkForUpdates()
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 12, weight: .semibold))
                                Text(viewModel.isUpdating ? "Checking..." : "Check for Updates")
                            }
                        }
                        .buttonStyle(FluentAccentButtonStyle())
                        .disabled(viewModel.isUpdating)

                        Button {
                            viewModel.openGitHub()
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: "arrow.up.right.square")
                                    .font(.system(size: 12, weight: .medium))
                                Text("View on GitHub")
                                    .font(.system(size: 13, weight: .medium))
                            }
                        }
                        .buttonStyle(FluentStandardButtonStyle(horizontalPadding: 14, verticalPadding: 6, minHeight: 32))
                    }
                    .padding(.top, 20)

                    if viewModel.updateStatusBannerVisible {
                        HStack(spacing: 12) {
                            Text(viewModel.updateStatusText)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(updateBannerColor)

                            if viewModel.showInstallUpdateButton {
                                Button(viewModel.installUpdateButtonTitle) {
                                    viewModel.installOrOpenUpdate()
                                }
                                .buttonStyle(FluentAccentButtonStyle(horizontalPadding: 12, verticalPadding: 4, minHeight: 26))
                                .disabled(!viewModel.isInstallButtonEnabled)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(fluent.subtleHover)
                        )
                        .padding(.top, 16)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.bottom, 14)

            // Changelog Card
            FluentCard(cornerRadius: 10, padding: EdgeInsets(top: 18, leading: 22, bottom: 18, trailing: 22)) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("What's New in v\(UpdateService.currentVersion)")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(fluent.textPrimary)
                        .padding(.bottom, 4)

                    changelogBullet("v0.3.4 — New 'IP Clean & AI Sanctions' card in Overview testing Antigravity, Gemini, and Flow for HTTP 403 restrictions with Clean AI OK (crowned green camel), Restricted 403 (seated orange camel), and Offline (red camel) states.")
                    changelogBullet("Native Apple Silicon (arm64) Swift 6 & Metal-accelerated architecture with minimal memory footprint and instant cold launch.")
                    changelogBullet("Overview dashboard with at-a-glance green, orange, and red camel status indicators plus public IP & location detection.")
                    changelogBullet("Iran VODs section testing website and CDN endpoints for Filimo, Namava, Filmnet, Aparat, Sheyda, Afarinak, and Telewebion.")
                    changelogBullet("Mini ping history sparkline graph in every row with subtle latency quality colors (<80 ms green, 80–200 ms neutral, >200 ms amber).")
                    changelogBullet("Add up to 3 persistent custom rows (Tag + Domain) on RealNet, IranAccess, and Iran VODs.")
                    changelogBullet("Built-in Speed Test with live throughput chart and 120Hz ProMotion animated camel indicator for RealNet and Iran routes.")
                    changelogBullet("Live Dark / Light theme toggle, optional macOS Menu Bar camel status icon, and one-click GitHub .dmg update checker.")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func badgePill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(fluent.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(Capsule().fill(fluent.subtleHover))
    }

    private func changelogBullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(fluent.accent)
                .frame(width: 5, height: 5)
                .padding(.top, 6)
            Text(text)
                .font(.system(size: 13))
                .foregroundStyle(fluent.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
