import SwiftUI

struct OverviewPageView: View {
    @Environment(\.fluent) private var fluent
    let viewModel: AppViewModel
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Overview")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(fluent.textPrimary)
                    Text("At-a-glance connection health and network identity")
                        .font(.system(size: 13))
                        .foregroundStyle(fluent.textSecondary)
                }

                Spacer()

                Button {
                    Task { await viewModel.checkOverview() }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 12, weight: .semibold))
                        Text(viewModel.isOverviewChecking ? "Checking..." : "Refresh")
                    }
                }
                .buttonStyle(FluentAccentButtonStyle())
                .disabled(viewModel.isOverviewChecking)
            }
            .padding(.bottom, 22)

            // Two Hero Camel Status Cards
            let columns = Array(repeating: GridItem(.flexible(), spacing: 14), count: compact ? 1 : 2)
            LazyVGrid(columns: columns, spacing: 14) {
                CamelHeroCard(label: "Internet Access", state: viewModel.internetCamel)
                CamelHeroCard(label: "Real Internet", state: viewModel.realNetCamel)
            }
            .padding(.bottom, 14)

            // Third Hero Card: IP Clean & AI Sanctions
            AiSanctionHeroCard(label: "IP Clean & AI Sanctions", state: viewModel.aiSanctionCard)
                .padding(.bottom, 14)

            // Network Identity Card (IP Address & Location)
            FluentCard(cornerRadius: 10, padding: EdgeInsets(top: 20, leading: 22, bottom: 20, trailing: 22)) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Your IP & Location")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(fluent.textSecondary)

                        Spacer()

                        HStack(spacing: 6) {
                            Button(viewModel.isIpHidden ? "Show IP" : "Hide IP") {
                                viewModel.toggleIpVisibility()
                            }
                            .buttonStyle(FluentStandardButtonStyle())

                            Button(viewModel.isIpCopied ? "Copied" : "Copy IP") {
                                viewModel.copyIpToPasteboard()
                            }
                            .buttonStyle(FluentStandardButtonStyle())
                            .disabled(viewModel.currentIp.isEmpty)
                        }
                    }
                    .padding(.bottom, 10)

                    Text(viewModel.displayedIpText)
                        .font(.system(size: 24, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(fluent.textPrimary)
                        .textSelection(.enabled)

                    HStack(spacing: 10) {
                        Text(viewModel.ipLocationText)
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(fluent.textSecondary)

                        if !viewModel.ipIspText.isEmpty {
                            Text(viewModel.ipIspText)
                                .font(.system(size: 13))
                                .foregroundStyle(fluent.textTertiary)
                        }
                    }
                    .padding(.top, 6)
                }
            }
        }
    }
}

private struct CamelHeroCard: View {
    @Environment(\.fluent) private var fluent
    let label: String
    let state: CamelCardState

    private var colors: (fg: Color, bg: Color) {
        switch state.color {
        case .green: return (fluent.online, fluent.onlineBg)
        case .red: return (fluent.offline, fluent.offlineBg)
        case .orange: return (fluent.orange, fluent.orangeBg)
        }
    }

    var body: some View {
        FluentCard(cornerRadius: 10, padding: EdgeInsets(top: 20, leading: 22, bottom: 20, trailing: 22)) {
            HStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(colors.bg)
                        .frame(width: 62, height: 62)

                    CamelSilhouetteShape()
                        .fill(colors.fg)
                        .frame(width: 38, height: 30)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(label)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(fluent.textSecondary)
                    Text(state.title)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(fluent.textPrimary)
                    Text(state.description)
                        .font(.system(size: 12))
                        .foregroundStyle(fluent.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
        }
    }
}

private struct AiSanctionHeroCard: View {
    @Environment(\.fluent) private var fluent
    let label: String
    let state: AiSanctionCardState

    private var colors: (fg: Color, bg: Color) {
        switch state.visual {
        case .clean: return (fluent.online, fluent.onlineBg)
        case .offline: return (fluent.offline, fluent.offlineBg)
        case .restricted, .checking: return (fluent.orange, fluent.orangeBg)
        }
    }

    var body: some View {
        FluentCard(cornerRadius: 10, padding: EdgeInsets(top: 20, leading: 22, bottom: 20, trailing: 22)) {
            HStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(colors.bg)
                        .frame(width: 62, height: 62)

                    ZStack {
                        switch state.visual {
                        case .clean:
                            AiCamelCrownShape()
                                .fill(Color(argbHex: "#F5B301"))
                                .overlay(
                                    AiCamelCrownShape()
                                        .stroke(Color(argbHex: "#B87A00"), style: StrokeStyle(lineWidth: 0.45, lineJoin: .round))
                                )
                            AiStandingCamelShape()
                                .fill(colors.fg)

                        case .offline:
                            AiStandingCamelShape()
                                .fill(colors.fg)

                        case .restricted, .checking:
                            AiSeatedCamelLegsShape()
                                .fill(colors.fg)
                                .opacity(0.72)
                            AiSeatedCamelBodyShape()
                                .fill(colors.fg)
                        }
                    }
                    .frame(width: 42, height: 36)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(label)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(fluent.textSecondary)
                    Text(state.title)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(fluent.textPrimary)
                    Text(state.description)
                        .font(.system(size: 12))
                        .foregroundStyle(fluent.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }
        }
    }
}
