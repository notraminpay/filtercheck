import FilterCheckCore
import SwiftUI

struct IranVodsPageView: View {
    @Environment(\.fluent) private var fluent
    @Bindable var viewModel: AppViewModel
    let compact: Bool

    private var customCount: Int {
        viewModel.iranVods.filter(\.isCustom).count
    }

    var body: some View {
        let allEndpoints = viewModel.iranVods.flatMap(\.allEndpoints)
        let summary = viewModel.summary(for: allEndpoints, lastChecked: viewModel.vodsLastChecked)

        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Iran VODs")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(fluent.textPrimary)
                    Text("Iranian streaming platforms — website and CDN latency")
                        .font(.system(size: 13))
                        .foregroundStyle(fluent.textSecondary)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            viewModel.isShowingAddVodForm.toggle()
                            viewModel.addVodError = nil
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .bold))
                            Text(customCount >= DefaultPresets.maxCustomPerPage
                                 ? "Add (\(DefaultPresets.maxCustomPerPage)/\(DefaultPresets.maxCustomPerPage))"
                                 : "Add")
                                .font(.system(size: 13, weight: .medium))
                        }
                    }
                    .buttonStyle(FluentStandardButtonStyle(horizontalPadding: 12, verticalPadding: 6, minHeight: 32))
                    .disabled(customCount >= DefaultPresets.maxCustomPerPage)
                    .help("Add up to \(DefaultPresets.maxCustomPerPage) custom VODs")

                    Button {
                        Task { await viewModel.checkVods() }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                            Text(viewModel.isVodsChecking ? "Testing..." : "Check All")
                        }
                    }
                    .buttonStyle(FluentAccentButtonStyle())
                    .disabled(viewModel.isVodsChecking)
                }
            }
            .padding(.bottom, 20)

            // Inline Add Custom VOD Form
            if viewModel.isShowingAddVodForm {
                FluentCard(
                    cornerRadius: 8,
                    padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
                    borderColor: fluent.accent
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Add Custom VOD")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(fluent.textPrimary)

                        HStack(alignment: .bottom, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Tag")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(fluent.textSecondary)
                                FluentTextField(placeholder: "e.g. Custom VOD", text: $viewModel.addVodTag) {
                                    viewModel.confirmAddVod()
                                }
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Domain (e.g. vod.ir)")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(fluent.textSecondary)
                                FluentTextField(placeholder: "vod.ir", text: $viewModel.addVodDomain) {
                                    viewModel.confirmAddVod()
                                }
                            }

                            HStack(spacing: 6) {
                                Button("Add") {
                                    viewModel.confirmAddVod()
                                }
                                .buttonStyle(FluentAccentButtonStyle())

                                Button("Cancel") {
                                    viewModel.isShowingAddVodForm = false
                                    viewModel.addVodError = nil
                                }
                                .buttonStyle(FluentStandardButtonStyle(minHeight: 32))
                                .keyboardShortcut(.escape, modifiers: [])
                            }
                        }

                        if let error = viewModel.addVodError {
                            Text(error)
                                .font(.system(size: 12))
                                .foregroundStyle(fluent.offline)
                        }
                    }
                }
                .padding(.bottom, 16)
            }

            // Summary Strip
            SummaryStripView(
                onlineLabel: "Endpoints Online",
                summary: summary,
                compact: compact
            )
            .padding(.bottom, 22)

            // VOD Cards
            LazyVStack(spacing: 8) {
                ForEach(viewModel.iranVods) { vod in
                    VodPlatformCard(
                        vod: vod,
                        onRefresh: { viewModel.refreshSingleVod(vod) },
                        onRemove: vod.isCustom ? { viewModel.removeCustomVod(vod) } : nil
                    )
                }
            }
        }
    }
}

private struct VodPlatformCard: View {
    @Environment(\.fluent) private var fluent
    let vod: VodItem
    let onRefresh: () -> Void
    let onRemove: (() -> Void)?

    var body: some View {
        FluentCard(
            cornerRadius: 8,
            padding: EdgeInsets(top: 12, leading: 16, bottom: 14, trailing: 16)
        ) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(vod.name)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(fluent.textPrimary)

                    Spacer()

                    HStack(spacing: 2) {
                        Button(action: onRefresh) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(FluentRowIconButtonStyle())
                        .disabled(!vod.isNotTesting)
                        .help("Test this platform")

                        if let onRemove {
                            Button(action: onRemove) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(FluentRowIconButtonStyle())
                            .help("Remove custom VOD")
                        }
                    }
                }
                .padding(.bottom, 4)

                Rectangle()
                    .fill(fluent.dividerStroke)
                    .frame(height: 1)
                    .padding(.vertical, 4)

                VodEndpointRow(endpoint: vod.website)

                if let cdn = vod.cdn {
                    VodEndpointRow(endpoint: cdn)
                }
            }
        }
    }
}

private struct VodEndpointRow: View {
    @Environment(\.fluent) private var fluent
    let endpoint: ServerItem

    var body: some View {
        HStack(spacing: 0) {
            StatusIndicatorView(status: endpoint.status, compact: true)
                .padding(.trailing, 10)

            Text(endpoint.displayName)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(fluent.textSecondary)
                .frame(width: 64, alignment: .leading)

            Text(endpoint.host)
                .font(.system(size: 12.5))
                .foregroundStyle(fluent.textTertiary)
                .lineLimit(1)

            Spacer(minLength: 10)

            SparklineView(data: endpoint.sparkline, status: endpoint.status, quality: endpoint.latencyQuality)
                .padding(.trailing, 8)

            StatusPillView(status: endpoint.status, text: endpoint.statusText, compact: true)
                .padding(.trailing, 8)

            Text(endpoint.pingText)
                .font(.system(size: 12.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(fluent.pingTextColor(for: endpoint))
                .frame(width: 66, alignment: .trailing)
        }
        .padding(.top, 6)
    }
}
