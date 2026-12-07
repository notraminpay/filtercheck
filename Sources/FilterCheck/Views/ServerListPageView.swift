import FilterCheckCore
import SwiftUI

struct ServerListPageView: View {
    @Environment(\.fluent) private var fluent
    @Bindable var viewModel: AppViewModel
    let isRealNet: Bool
    let compact: Bool

    private var servers: [ServerItem] {
        isRealNet ? viewModel.realNetServers : viewModel.iranAccessServers
    }

    private var isChecking: Bool {
        isRealNet ? viewModel.isRealChecking : viewModel.isIranChecking
    }

    private var lastChecked: Date? {
        isRealNet ? viewModel.realLastChecked : viewModel.iranLastChecked
    }

    private var customCount: Int {
        servers.filter(\.isCustom).count
    }

    var body: some View {
        let summary = viewModel.summary(for: servers, lastChecked: lastChecked)

        VStack(alignment: .leading, spacing: 0) {
            // Header + Action Buttons
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(isRealNet ? "RealNet" : "IranAccess")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(fluent.textPrimary)
                    Text(isRealNet
                         ? "Global internet & services reachability and latency"
                         : "Domestic Iranian services connectivity and latency")
                        .font(.system(size: 13))
                        .foregroundStyle(fluent.textSecondary)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            viewModel.isShowingAddServerForm.toggle()
                            viewModel.addServerError = nil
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
                    .help("Add up to \(DefaultPresets.maxCustomPerPage) custom servers")

                    Button {
                        Task { await viewModel.checkServerSection(isRealNet: isRealNet) }
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .semibold))
                            Text(isChecking ? "Testing..." : "Check All")
                        }
                    }
                    .buttonStyle(FluentAccentButtonStyle())
                    .disabled(isChecking)
                }
            }
            .padding(.bottom, 20)

            // Inline Add Custom Server Form
            if viewModel.isShowingAddServerForm {
                FluentCard(
                    cornerRadius: 8,
                    padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
                    borderColor: fluent.accent
                ) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Add Custom Server")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(fluent.textPrimary)

                        HStack(alignment: .bottom, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Tag")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(fluent.textSecondary)
                                FluentTextField(placeholder: "e.g. My Server", text: $viewModel.addServerTag) {
                                    viewModel.confirmAddServer(isRealNet: isRealNet)
                                }
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Domain (e.g. example.com)")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(fluent.textSecondary)
                                FluentTextField(placeholder: "example.com", text: $viewModel.addServerDomain) {
                                    viewModel.confirmAddServer(isRealNet: isRealNet)
                                }
                            }

                            HStack(spacing: 6) {
                                Button("Add") {
                                    viewModel.confirmAddServer(isRealNet: isRealNet)
                                }
                                .buttonStyle(FluentAccentButtonStyle())

                                Button("Cancel") {
                                    viewModel.isShowingAddServerForm = false
                                    viewModel.addServerError = nil
                                }
                                .buttonStyle(FluentStandardButtonStyle(minHeight: 32))
                                .keyboardShortcut(.escape, modifiers: [])
                            }
                        }

                        if let error = viewModel.addServerError {
                            Text(error)
                                .font(.system(size: 12))
                                .foregroundStyle(fluent.offline)
                        }
                    }
                }
                .padding(.bottom, 16)
            }

            // 3-Card Summary Strip
            SummaryStripView(
                onlineLabel: "Reachability",
                summary: summary,
                compact: compact
            )
            .padding(.bottom, 22)

            // Column Header
            HStack {
                Text("Server")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(fluent.textTertiary)
                Spacer()
                Text("Status & Ping")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(fluent.textTertiary)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)

            // Server Rows
            LazyVStack(spacing: 6) {
                ForEach(servers) { item in
                    ServerRowCard(
                        item: item,
                        onRefresh: { viewModel.refreshSingleServer(item, isRealNet: isRealNet) },
                        onRemove: item.isCustom ? { viewModel.removeCustomServer(item, isRealNet: isRealNet) } : nil
                    )
                }
            }
        }
    }
}

struct SummaryStripView: View {
    @Environment(\.fluent) private var fluent
    let onlineLabel: String
    let summary: SectionSummary
    let compact: Bool

    private var dotColor: Color {
        switch summary.dotState {
        case .testing: return fluent.testing
        case .online: return fluent.online
        case .partial: return fluent.orange
        case .offline: return fluent.offline
        }
    }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: compact ? 1 : 3)
        LazyVGrid(columns: columns, spacing: 10) {
            FluentCard(cornerRadius: 8, padding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(onlineLabel)
                        .font(.system(size: 12))
                        .foregroundStyle(fluent.textSecondary)
                    HStack(spacing: 8) {
                        Circle()
                            .fill(dotColor)
                            .frame(width: 9, height: 9)
                        Text(summary.onlineText)
                            .font(.system(size: 17, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(fluent.textPrimary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            FluentCard(cornerRadius: 8, padding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Average Ping")
                        .font(.system(size: 12))
                        .foregroundStyle(fluent.textSecondary)
                    Text(summary.avgPingText)
                        .font(.system(size: 17, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(fluent.textPrimary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            FluentCard(cornerRadius: 8, padding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16)) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Last Checked")
                        .font(.system(size: 12))
                        .foregroundStyle(fluent.textSecondary)
                    Text(summary.lastCheckedText)
                        .font(.system(size: 17, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(fluent.textPrimary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct ServerRowCard: View {
    @Environment(\.fluent) private var fluent
    let item: ServerItem
    let onRefresh: () -> Void
    let onRemove: (() -> Void)?

    var body: some View {
        FluentCard(
            cornerRadius: 8,
            padding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16),
            hoverHighlight: true
        ) {
            HStack(spacing: 0) {
                StatusIndicatorView(status: item.status)
                    .padding(.trailing, 12)

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.displayName)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(fluent.textPrimary)
                        .lineLimit(1)
                    if item.showHostSubtitle {
                        Text(item.host)
                            .font(.system(size: 12))
                            .foregroundStyle(fluent.textTertiary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 10)

                SparklineView(data: item.sparkline, status: item.status, quality: item.latencyQuality)
                    .padding(.trailing, 10)

                StatusPillView(status: item.status, text: item.statusText)
                    .padding(.trailing, 10)

                Text(item.pingText)
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(fluent.pingTextColor(for: item))
                    .frame(width: 68, alignment: .trailing)
                    .padding(.trailing, 8)

                HStack(spacing: 2) {
                    Button(action: onRefresh) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(FluentRowIconButtonStyle())
                    .disabled(!item.isNotTesting)
                    .help("Test this server")

                    if let onRemove {
                        Button(action: onRemove) {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(FluentRowIconButtonStyle())
                        .help("Remove custom server")
                    }
                }
            }
        }
    }
}
