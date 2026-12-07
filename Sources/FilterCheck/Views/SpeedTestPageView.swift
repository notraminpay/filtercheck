import FilterCheckCore
import SwiftUI

struct SpeedTestPageView: View {
    @Environment(\.fluent) private var fluent
    let viewModel: AppViewModel
    let compact: Bool

    private var activeSeriesColor: Color {
        viewModel.speedPhase == .upload ? fluent.online : fluent.accent
    }

    private var phaseDotColor: Color {
        switch viewModel.speedPhase {
        case .idle:
            return viewModel.speedRoute == .realNet ? fluent.accent : fluent.orange
        case .selectingServer:
            return fluent.testing
        case .ping:
            return fluent.orange
        case .download:
            return fluent.accent
        case .upload, .completed:
            return fluent.online
        case .cancelled:
            return fluent.textTertiary
        case .error:
            return fluent.offline
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header + Segmented Route Toggle
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Speed Test")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(fluent.textPrimary)
                    Text("Measure download, upload, ping & jitter across routes")
                        .font(.system(size: 13))
                        .foregroundStyle(fluent.textSecondary)
                }

                Spacer()

                // Fluent 2 Segmented Route Toggle
                HStack(spacing: 2) {
                    routePillButton(
                        title: "RealNet",
                        isSelected: viewModel.speedRoute == .realNet,
                        selectedBg: fluent.accent,
                        selectedFg: fluent.accentText,
                        dotColor: viewModel.speedRoute == .realNet ? fluent.accentText : fluent.accent
                    ) {
                        viewModel.selectSpeedRoute(.realNet)
                    }

                    routePillButton(
                        title: "IranAccess",
                        isSelected: viewModel.speedRoute == .iranAccess,
                        selectedBg: fluent.orange,
                        selectedFg: .white,
                        dotColor: viewModel.speedRoute == .iranAccess ? .white : fluent.orange
                    ) {
                        viewModel.selectSpeedRoute(.iranAccess)
                    }
                }
                .padding(4)
                .background(
                    Capsule()
                        .fill(fluent.cardBg)
                        .overlay(Capsule().strokeBorder(fluent.cardStroke, lineWidth: 1))
                )
                .disabled(viewModel.isSpeedTestRunning)
            }
            .padding(.bottom, 18)

            // Hero Speedometer + Live Curve + Desert Camel Stage Card
            FluentCard(cornerRadius: 12, padding: EdgeInsets(top: 18, leading: 22, bottom: 18, trailing: 22)) {
                VStack(spacing: 14) {
                    // Top Bar: Phase Pill + Server Badge
                    HStack {
                        HStack(spacing: 7) {
                            Circle()
                                .fill(phaseDotColor)
                                .frame(width: 8, height: 8)
                            Text(viewModel.speedPhaseText)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(fluent.textPrimary)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(fluent.subtleHover))

                        Spacer()

                        HStack(spacing: 4) {
                            Image(systemName: "server.rack")
                                .font(.system(size: 11))
                                .foregroundStyle(fluent.textSecondary)
                                .padding(.trailing, 3)
                            Text("Server:")
                                .font(.system(size: 12))
                                .foregroundStyle(fluent.textTertiary)
                            Text(viewModel.speedServerName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(fluent.textPrimary)
                            Text("•  \(viewModel.speedServerHost)")
                                .font(.system(size: 11.5))
                                .foregroundStyle(fluent.textTertiary)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(fluent.subtleHover))
                    }

                    // Center Gauge + Live Curve + CTA
                    HStack(alignment: .center, spacing: 18) {
                        // 240-Degree Arc Speedometer Gauge
                        ZStack {
                            SpeedGaugeArcShape(fraction: 1.0)
                                .stroke(fluent.dividerStroke, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                                .frame(width: 176, height: 176)

                            SpeedGaugeArcShape(fraction: SpeedGaugeMath.gaugeFraction(forMbps: viewModel.targetGaugeMbps))
                                .stroke(activeSeriesColor, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                                .frame(width: 176, height: 176)
                                .animation(.easeOut(duration: 0.14), value: viewModel.targetGaugeMbps)

                            // Scale labels
                            Text("0")
                                .font(.system(size: 10))
                                .foregroundStyle(fluent.textTertiary)
                                .offset(x: -76, y: 66)
                            Text("50")
                                .font(.system(size: 10))
                                .foregroundStyle(fluent.textTertiary)
                                .offset(x: 0, y: -88)
                            Text("500+")
                                .font(.system(size: 10))
                                .foregroundStyle(fluent.textTertiary)
                                .offset(x: 74, y: 66)

                            // Center Readout
                            VStack(spacing: 0) {
                                Text(viewModel.speedGaugePhaseTag)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(fluent.textTertiary)
                                Text(String(format: "%.1f", viewModel.targetGaugeMbps))
                                    .font(.system(size: 38, weight: .bold))
                                    .monospacedDigit()
                                    .contentTransition(.numericText())
                                    .foregroundStyle(fluent.textPrimary)
                                Text("Mbps")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(fluent.textSecondary)
                            }
                            .offset(y: 6)
                        }
                        .frame(width: 206, height: 186)

                        // Right Column: Live Throughput Curve + Start/Stop CTA
                        VStack(alignment: .leading, spacing: 12) {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(viewModel.speedGraphTitle)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundStyle(fluent.textSecondary)
                                    Spacer()
                                    if !viewModel.speedGraphPeakText.isEmpty {
                                        Text(viewModel.speedGraphPeakText)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .monospacedDigit()
                                            .foregroundStyle(activeSeriesColor)
                                    }
                                }

                                LiveThroughputChart(
                                    samples: viewModel.speedChartSamples,
                                    accentColor: activeSeriesColor
                                )
                                .frame(height: 64)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(fluent.subtleHover)
                            )

                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 14) {
                                    Button {
                                        viewModel.toggleSpeedTest()
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: viewModel.isSpeedTestRunning ? "stop.fill" : "play.fill")
                                                .font(.system(size: 12))
                                            Text(viewModel.isSpeedTestRunning ? "Stop Test" : "Start Speed Test")
                                                .font(.system(size: 13.5, weight: .semibold))
                                        }
                                    }
                                    .buttonStyle(FluentAccentButtonStyle(horizontalPadding: 22, verticalPadding: 10, minHeight: 38))

                                    Text(viewModel.speedCamelMoodText)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(fluent.textSecondary)
                                        .lineLimit(2)
                                }

                                if let error = viewModel.speedErrorMessage {
                                    Text(error)
                                        .font(.system(size: 12))
                                        .foregroundStyle(fluent.offline)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }

                    // Scenic 120Hz Desert Track & Articulated Camel
                    CamelDesertStageView(
                        isRunning: viewModel.isSpeedTestRunning,
                        phase: viewModel.speedPhase,
                        currentMbps: viewModel.targetGaugeMbps
                    )
                }
            }
            .padding(.bottom, 14)

            // 4 Live Metric Cards: Download, Upload, Ping, Jitter
            let metricColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: compact ? 2 : 4)
            LazyVGrid(columns: metricColumns, spacing: 10) {
                SpeedMetricCard(
                    icon: "arrow.down",
                    iconColor: fluent.accent,
                    title: "Download",
                    value: viewModel.speedDownloadValue,
                    unit: "Mbps",
                    subtitle: viewModel.speedDownloadSub,
                    highlightColor: viewModel.speedPhase == .download ? fluent.accent : nil
                )

                SpeedMetricCard(
                    icon: "arrow.up",
                    iconColor: fluent.online,
                    title: "Upload",
                    value: viewModel.speedUploadValue,
                    unit: "Mbps",
                    subtitle: viewModel.speedUploadSub,
                    highlightColor: viewModel.speedPhase == .upload ? fluent.online : nil
                )

                SpeedMetricCard(
                    icon: "bolt.fill",
                    iconColor: fluent.orange,
                    title: "Ping",
                    value: viewModel.speedPingValue,
                    unit: "ms",
                    subtitle: viewModel.speedPingSub,
                    highlightColor: viewModel.speedPhase == .ping ? fluent.orange : nil
                )

                SpeedMetricCard(
                    icon: "waveform.path.ecg",
                    iconColor: fluent.accent,
                    title: "Jitter",
                    value: viewModel.speedJitterValue,
                    unit: "ms",
                    subtitle: viewModel.speedJitterSub,
                    highlightColor: viewModel.speedPhase == .ping ? fluent.accent : nil
                )
            }
        }
    }

    private func routePillButton(
        title: String,
        isSelected: Bool,
        selectedBg: Color,
        selectedFg: Color,
        dotColor: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 7, height: 7)
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundStyle(isSelected ? selectedFg : fluent.textSecondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Capsule().fill(isSelected ? selectedBg : .clear))
        }
        .buttonStyle(.plain)
    }
}

private struct LiveThroughputChart: View {
    let samples: [Double]
    let accentColor: Color

    var body: some View {
        Canvas { ctx, size in
            guard samples.count >= 2, size.width > 4, size.height > 4 else { return }
            let maxVal = max(10.0, (samples.max() ?? 10.0) * 1.15)
            let count = samples.count

            var line = Path()
            var fill = Path()
            fill.move(to: CGPoint(x: 0, y: size.height))

            for (i, sample) in samples.enumerated() {
                let x = CGFloat(i) / CGFloat(count - 1) * size.width
                let normalized = min(1.0, max(0.0, sample / maxVal))
                let y = size.height - CGFloat(normalized) * (size.height - 6) - 3
                let pt = CGPoint(x: x, y: y)
                if i == 0 {
                    line.move(to: pt)
                } else {
                    line.addLine(to: pt)
                }
                fill.addLine(to: pt)
            }

            fill.addLine(to: CGPoint(x: size.width, y: size.height))
            fill.closeSubpath()

            ctx.fill(fill, with: .color(accentColor.opacity(0.18)))
            ctx.stroke(
                line,
                with: .color(accentColor),
                style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
            )
        }
        .clipped()
    }
}

private struct SpeedMetricCard: View {
    @Environment(\.fluent) private var fluent
    let icon: String
    let iconColor: Color
    let title: String
    let value: String
    let unit: String
    let subtitle: String
    let highlightColor: Color?

    var body: some View {
        FluentCard(
            cornerRadius: 10,
            padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
            borderColor: highlightColor
        ) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: icon)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundStyle(iconColor)
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(fluent.textSecondary)
                }

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(value)
                        .font(.system(size: 22, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(fluent.textPrimary)
                    Text(unit)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(fluent.textTertiary)
                }
                .padding(.top, 8)

                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundStyle(fluent.textTertiary)
                    .padding(.top, 4)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
