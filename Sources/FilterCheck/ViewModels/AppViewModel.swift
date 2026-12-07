import AppKit
import FilterCheckCore
import Foundation
import Observation
import SwiftUI

enum NavPage: String, CaseIterable, Identifiable {
    case overview
    case realNet
    case iranAccess
    case iranVods
    case speedTest
    case settings
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "Overview"
        case .realNet: return "RealNet"
        case .iranAccess: return "IranAccess"
        case .iranVods: return "Iran VODs"
        case .speedTest: return "Speed Test"
        case .settings: return "Settings"
        case .about: return "About"
        }
    }

    var windowTitle: String {
        "\(title) — FilterCheck"
    }

    var systemIcon: String {
        switch self {
        case .overview: return "square.grid.2x2.fill"
        case .realNet: return "antenna.radiowaves.left.and.right"
        case .iranAccess: return "globe"
        case .iranVods: return "play.tv"
        case .speedTest: return "gauge.with.dots.needle.67percent"
        case .settings: return "gearshape"
        case .about: return "info.circle"
        }
    }
}

enum CamelHealthColor: Sendable, Equatable {
    case green
    case orange
    case red
}

struct CamelCardState: Equatable {
    var color: CamelHealthColor
    var title: String
    var description: String
}

enum AiSanctionVisual: Sendable, Equatable {
    case checking
    case clean
    case restricted
    case offline
}

struct AiSanctionCardState: Equatable {
    var visual: AiSanctionVisual
    var title: String
    var description: String
}

struct SectionSummary {
    let onlineText: String
    let dotState: SummaryDotState
    let avgPingText: String
    let lastCheckedText: String
}

enum SummaryDotState {
    case testing
    case online
    case partial
    case offline
}

enum UpdateBannerTone {
    case neutral
    case online
    case accent
    case offline
}

@Observable
@MainActor
final class AppViewModel {
    private let connectivity = ConnectivityService()
    private let speedTest = SpeedTestService()
    private let updater = UpdateService()

    var settings: AppSettings
    var activePage: NavPage = .overview

    // MARK: - Overview State
    var isOverviewChecking = false
    var internetCamel = CamelCardState(
        color: .orange,
        title: "Checking...",
        description: "Testing basic internet connectivity"
    )
    var realNetCamel = CamelCardState(
        color: .orange,
        title: "Checking...",
        description: "Testing unrestricted global reachability"
    )
    var aiSanctionCard = AiSanctionCardState(
        visual: .checking,
        title: "Checking...",
        description: "Testing Antigravity, Gemini & Flow for 403 sanctions"
    )
    var currentIp = ""
    var isIpHidden = false
    var ipLocationText = "Locating network..."
    var ipIspText = ""
    var isIpCopied = false

    // MARK: - Server & VOD Lists
    var realNetServers: [ServerItem]
    var iranAccessServers: [ServerItem]
    var iranVods: [VodItem]

    var isRealChecking = false
    var isIranChecking = false
    var isVodsChecking = false

    var realLastChecked: Date?
    var iranLastChecked: Date?
    var vodsLastChecked: Date?

    // Inline Add Custom Forms
    var isShowingAddServerForm = false
    var addServerTag = ""
    var addServerDomain = ""
    var addServerError: String?

    var isShowingAddVodForm = false
    var addVodTag = ""
    var addVodDomain = ""
    var addVodError: String?

    // MARK: - Speed Test State
    var speedRoute: SpeedTestRoute = .realNet
    var isSpeedTestRunning = false
    var speedPhase: SpeedTestPhase = .idle
    var speedServerName = "Cloudflare Global Edge"
    var speedServerHost = "speed.cloudflare.com"
    var speedPhaseText = "Ready to test"
    var speedGaugePhaseTag = "READY"
    var targetGaugeMbps: Double = 0
    var speedChartSamples: [Double] = []
    var speedGraphTitle = "Live Throughput Curve"
    var speedGraphPeakText = ""
    var speedErrorMessage: String?
    var speedCamelMoodText = "Camel is resting on the dunes"

    var speedDownloadValue = "--"
    var speedDownloadSub = "Peak: --"
    var speedUploadValue = "--"
    var speedUploadSub = "Peak: --"
    var speedPingValue = "--"
    var speedPingSub = "Latency"
    var speedJitterValue = "--"
    var speedJitterSub = "Stability"

    private var speedTestTask: Task<Void, Never>?

    // MARK: - Update State
    var latestUpdate: UpdateCheckResult?
    var isUpdating = false
    var updateStatusBannerVisible = false
    var updateStatusText = ""
    var updateStatusTone: UpdateBannerTone = .neutral
    var showInstallUpdateButton = false
    var installUpdateButtonTitle = "Install Update"
    var isInstallButtonEnabled = true

    private var hasStartedInitialChecks = false

    private static let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        return df
    }()

    init() {
        let loaded = SettingsService.load()
        self.settings = loaded

        var real = DefaultPresets.realNetServers()
        for entry in loaded.customRealNet.prefix(DefaultPresets.maxCustomPerPage)
            where !entry.tag.isEmpty && !entry.domain.isEmpty {
            real.append(DefaultPresets.customServer(tag: entry.tag, domain: entry.domain))
        }
        self.realNetServers = real

        var iran = DefaultPresets.iranAccessServers()
        for entry in loaded.customIranAccess.prefix(DefaultPresets.maxCustomPerPage)
            where !entry.tag.isEmpty && !entry.domain.isEmpty {
            iran.append(DefaultPresets.customServer(tag: entry.tag, domain: entry.domain))
        }
        self.iranAccessServers = iran

        var vods = DefaultPresets.iranVods()
        for entry in loaded.customIranVods.prefix(DefaultPresets.maxCustomPerPage)
            where !entry.tag.isEmpty && !entry.domain.isEmpty {
            vods.append(VodItem(name: entry.tag, websiteHost: entry.domain, cdnHost: nil, isCustom: true))
        }
        self.iranVods = vods

        let preview = SpeedTestService.defaultServerPreview(for: .realNet)
        self.speedServerName = preview.name
        self.speedServerHost = preview.host
    }

    // MARK: - Appearance & Settings

    var showMenuBarIcon: Bool {
        get { settings.showMenuBarIcon }
        set {
            guard settings.showMenuBarIcon != newValue else { return }
            settings.showMenuBarIcon = newValue
            SettingsService.save(settings)
        }
    }

    func resolveIsDark(systemScheme: ColorScheme) -> Bool {
        switch settings.theme.lowercased() {
        case "dark": return true
        case "light": return false
        default: return systemScheme == .dark
        }
    }

    func setDarkTheme(_ isDark: Bool) {
        settings.theme = isDark ? "Dark" : "Light"
        SettingsService.save(settings)
    }

    func navigate(to page: NavPage) {
        activePage = page
        isShowingAddServerForm = false
        addServerError = nil
        isShowingAddVodForm = false
        addVodError = nil
    }

    // MARK: - Startup Checks

    func startInitialChecksIfNeeded() {
        guard !hasStartedInitialChecks else { return }
        hasStartedInitialChecks = true

        Task { await checkOverview() }
        Task { await checkServerSection(isRealNet: true) }
        Task { await checkServerSection(isRealNet: false) }
        Task { await checkVods() }
    }

    // MARK: - Overview Logic

    var displayedIpText: String {
        if currentIp.isEmpty {
            return isOverviewChecking ? "Detecting..." : "Unavailable"
        }
        return isIpHidden ? "•••.•••.•••.•••" : currentIp
    }

    /// Overall camel status for the macOS Menu Bar icon
    var menuBarHealthColor: CamelHealthColor {
        if realNetCamel.color == .green && internetCamel.color == .green {
            return .green
        }
        if internetCamel.color == .red {
            return .red
        }
        if realNetCamel.color == .red {
            return .red
        }
        return .orange
    }

    func toggleIpVisibility() {
        isIpHidden.toggle()
    }

    func copyIpToPasteboard() {
        guard !currentIp.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(currentIp, forType: .string)
        isIpCopied = true
        Task {
            try? await Task.sleep(for: .milliseconds(1400))
            isIpCopied = false
        }
    }

    func checkOverview() async {
        guard !isOverviewChecking else { return }
        isOverviewChecking = true

        internetCamel = CamelCardState(
            color: .orange,
            title: "Checking...",
            description: "Testing basic internet connectivity"
        )
        realNetCamel = CamelCardState(
            color: .orange,
            title: "Checking...",
            description: "Testing unrestricted global reachability"
        )
        aiSanctionCard = AiSanctionCardState(
            visual: .checking,
            title: "Checking...",
            description: "Testing Antigravity, Gemini & Flow for 403 sanctions"
        )
        ipLocationText = "Locating network..."
        ipIspText = ""

        async let basicCheck: Void = runBasicOverviewCheck()
        async let realCheck: Void = runRealNetOverviewCheck()
        async let aiCheck: Void = runAiSanctionOverviewCheck()
        async let ipCheck: Void = runIpOverviewCheck()

        _ = await (basicCheck, realCheck, aiCheck, ipCheck)
        isOverviewChecking = false
    }

    private func runBasicOverviewCheck() async {
        async let g = connectivity.checkHost("google.com")
        async let m = connectivity.checkHost("microsoft.com")
        let results = await [g, m]
        let onlineCount = results.filter(\.isOnline).count

        if onlineCount == 2 {
            internetCamel = CamelCardState(
                color: .green,
                title: "Connected",
                description: "Your internet connection is online"
            )
        } else if onlineCount == 1 {
            internetCamel = CamelCardState(
                color: .orange,
                title: "Partial",
                description: "Limited basic internet reachability"
            )
        } else {
            internetCamel = CamelCardState(
                color: .red,
                title: "Offline",
                description: "No basic internet connection detected"
            )
        }
    }

    private func runRealNetOverviewCheck() async {
        async let p = connectivity.checkHost("pornhub.com")
        async let x = connectivity.checkHost("x.com")
        let results = await [p, x]
        let onlineCount = results.filter(\.isOnline).count

        if onlineCount == 2 {
            realNetCamel = CamelCardState(
                color: .green,
                title: "Unrestricted",
                description: "You have open, unfiltered internet access"
            )
        } else if onlineCount == 1 {
            realNetCamel = CamelCardState(
                color: .orange,
                title: "Partial",
                description: "Some restricted routes are reachable"
            )
        } else {
            realNetCamel = CamelCardState(
                color: .red,
                title: "Filtered",
                description: "Global routes appear censored or blocked"
            )
        }
    }

    private func runAiSanctionOverviewCheck() async {
        let targets: [(label: String, url: String)] = [
            ("Antigravity", "https://antigravity.google.com/"),
            ("Gemini", "https://gemini.google.com/"),
            ("Flow", "https://flow.google.com/")
        ]

        async let r0 = connectivity.checkAiSanction(url: targets[0].url)
        async let r1 = connectivity.checkAiSanction(url: targets[1].url)
        async let r2 = connectivity.checkAiSanction(url: targets[2].url)
        let results = await [r0, r1, r2]

        let cleanCount = results.filter { $0.status == .clean }.count
        let restrictedCount = results.filter { $0.status == .restricted403 }.count

        let restrictedNames = zip(targets, results)
            .filter { $0.1.status == .restricted403 }
            .map { $0.0.label }

        if restrictedCount > 0 {
            let affected = restrictedNames.joined(separator: ", ")
            aiSanctionCard = AiSanctionCardState(
                visual: .restricted,
                title: "Restricted 403",
                description: "403 restriction detected on \(affected) (\(cleanCount)/\(results.count) clean)"
            )
        } else if cleanCount == results.count {
            aiSanctionCard = AiSanctionCardState(
                visual: .clean,
                title: "Clean AI OK",
                description: "Antigravity, Gemini & Flow are all clean and accessible"
            )
        } else if cleanCount >= 2 {
            aiSanctionCard = AiSanctionCardState(
                visual: .clean,
                title: "Clean AI OK",
                description: "\(cleanCount)/\(results.count) AI endpoints are clean and accessible"
            )
        } else {
            aiSanctionCard = AiSanctionCardState(
                visual: .offline,
                title: "Offline",
                description: "Unable to reach Antigravity, Gemini or Flow"
            )
        }
    }

    private func runIpOverviewCheck() async {
        let identity = await connectivity.getNetworkIdentity()
        currentIp = identity.success ? identity.ipAddress : ""
        ipLocationText = identity.location
        ipIspText = identity.isp.isEmpty ? "" : "•  \(identity.isp)"
    }

    // MARK: - RealNet & IranAccess Logic

    func badgeText(for servers: [ServerItem]) -> String {
        let anyDone = servers.contains { $0.status != .testing }
        let online = servers.filter(\.isOnline).count
        return anyDone ? "\(online)/\(servers.count)" : "\(servers.count)"
    }

    var vodsBadgeText: String {
        let allEndpoints = iranVods.flatMap(\.allEndpoints)
        let anyDone = allEndpoints.contains { $0.status != .testing }
        let onlineVods = iranVods.filter { $0.website.isOnline }.count
        return anyDone ? "\(onlineVods)/\(iranVods.count)" : "\(iranVods.count)"
    }

    func summary(for items: [ServerItem], lastChecked: Date?) -> SectionSummary {
        let total = items.count
        let online = items.filter(\.isOnline).count
        let testing = items.filter(\.isTesting).count

        let onlineText: String
        let dotState: SummaryDotState

        if testing == total {
            onlineText = "Testing..."
            dotState = .testing
        } else {
            onlineText = "\(online) / \(total) Online"
            if testing > 0 {
                dotState = .testing
            } else if online == total {
                dotState = .online
            } else if online == 0 {
                dotState = .offline
            } else {
                dotState = .partial
            }
        }

        let validPings = items.compactMap { $0.isOnline ? $0.pingMs : nil }
        let avgPingText: String
        if validPings.isEmpty {
            avgPingText = "-- ms"
        } else {
            let avg = Double(validPings.reduce(0, +)) / Double(validPings.count)
            avgPingText = "\(Int(avg.rounded())) ms"
        }

        let lastCheckedText = lastChecked.map { Self.timeFormatter.string(from: $0) } ?? "--:--:--"
        return SectionSummary(
            onlineText: onlineText,
            dotState: dotState,
            avgPingText: avgPingText,
            lastCheckedText: lastCheckedText
        )
    }

    func checkServerSection(isRealNet: Bool) async {
        if isRealNet {
            guard !isRealChecking else { return }
            isRealChecking = true
        } else {
            guard !isIranChecking else { return }
            isIranChecking = true
        }

        let servers = isRealNet ? realNetServers : iranAccessServers
        for srv in servers {
            srv.beginTesting()
        }

        await withTaskGroup(of: Void.self) { group in
            for srv in servers {
                let target = srv.effectivePingTarget
                group.addTask {
                    let result = await self.connectivity.checkHost(target)
                    await MainActor.run {
                        srv.recordResult(isOnline: result.isOnline, pingMs: result.pingMs)
                    }
                }
            }
        }

        if isRealNet {
            isRealChecking = false
            realLastChecked = Date()
        } else {
            isIranChecking = false
            iranLastChecked = Date()
        }
    }

    func refreshSingleServer(_ item: ServerItem, isRealNet: Bool) {
        item.beginTesting()
        let target = item.effectivePingTarget
        Task {
            let result = await connectivity.checkHost(target)
            item.recordResult(isOnline: result.isOnline, pingMs: result.pingMs)
            if isRealNet {
                realLastChecked = Date()
            } else {
                iranLastChecked = Date()
            }
        }
    }

    func confirmAddServer(isRealNet: Bool) {
        let currentCustom = (isRealNet ? realNetServers : iranAccessServers).filter(\.isCustom).count
        guard currentCustom < DefaultPresets.maxCustomPerPage else {
            addServerError = "You can add up to \(DefaultPresets.maxCustomPerPage) custom servers on this page."
            return
        }

        let tag = addServerTag.trimmingCharacters(in: .whitespacesAndNewlines)
        let domain = DomainValidator.normalize(addServerDomain)

        guard !tag.isEmpty else {
            addServerError = "Please enter a tag name."
            return
        }
        guard DomainValidator.isValidDomainOrIP(domain) else {
            addServerError = "Please enter a valid domain (e.g. example.com) or IP address."
            return
        }

        let item = DefaultPresets.customServer(tag: tag, domain: domain)
        if isRealNet {
            realNetServers.append(item)
            settings.customRealNet.append(CustomServerEntry(tag: tag, domain: domain))
        } else {
            iranAccessServers.append(item)
            settings.customIranAccess.append(CustomServerEntry(tag: tag, domain: domain))
        }
        SettingsService.save(settings)

        addServerTag = ""
        addServerDomain = ""
        addServerError = nil
        isShowingAddServerForm = false

        refreshSingleServer(item, isRealNet: isRealNet)
    }

    func removeCustomServer(_ item: ServerItem, isRealNet: Bool) {
        guard item.isCustom else { return }
        if isRealNet {
            realNetServers.removeAll { $0.id == item.id }
            if let idx = settings.customRealNet.firstIndex(where: {
                $0.tag == item.displayName && $0.domain.caseInsensitiveCompare(item.host) == .orderedSame
            }) {
                settings.customRealNet.remove(at: idx)
            }
        } else {
            iranAccessServers.removeAll { $0.id == item.id }
            if let idx = settings.customIranAccess.firstIndex(where: {
                $0.tag == item.displayName && $0.domain.caseInsensitiveCompare(item.host) == .orderedSame
            }) {
                settings.customIranAccess.remove(at: idx)
            }
        }
        SettingsService.save(settings)
    }

    // MARK: - Iran VODs Logic

    func checkVods() async {
        guard !isVodsChecking else { return }
        isVodsChecking = true

        let allEndpoints = iranVods.flatMap(\.allEndpoints)
        for ep in allEndpoints {
            ep.beginTesting()
        }

        await withTaskGroup(of: Void.self) { group in
            for ep in allEndpoints {
                let target = ep.effectivePingTarget
                group.addTask {
                    let result = await self.connectivity.checkHost(target)
                    await MainActor.run {
                        ep.recordResult(isOnline: result.isOnline, pingMs: result.pingMs)
                    }
                }
            }
        }

        isVodsChecking = false
        vodsLastChecked = Date()
    }

    func refreshSingleVod(_ vod: VodItem) {
        let endpoints = vod.allEndpoints
        for ep in endpoints {
            ep.beginTesting()
        }
        Task {
            await withTaskGroup(of: Void.self) { group in
                for ep in endpoints {
                    let target = ep.effectivePingTarget
                    group.addTask {
                        let result = await self.connectivity.checkHost(target)
                        await MainActor.run {
                            ep.recordResult(isOnline: result.isOnline, pingMs: result.pingMs)
                        }
                    }
                }
            }
            vodsLastChecked = Date()
        }
    }

    func confirmAddVod() {
        let currentCustom = iranVods.filter(\.isCustom).count
        guard currentCustom < DefaultPresets.maxCustomPerPage else {
            addVodError = "You can add up to \(DefaultPresets.maxCustomPerPage) custom VODs."
            return
        }

        let tag = addVodTag.trimmingCharacters(in: .whitespacesAndNewlines)
        let domain = DomainValidator.normalize(addVodDomain)

        guard !tag.isEmpty else {
            addVodError = "Please enter a tag name."
            return
        }
        guard DomainValidator.isValidDomainOrIP(domain) else {
            addVodError = "Please enter a valid domain (e.g. vod.ir) or IP address."
            return
        }

        let vod = VodItem(name: tag, websiteHost: domain, cdnHost: nil, isCustom: true)
        iranVods.append(vod)
        settings.customIranVods.append(CustomServerEntry(tag: tag, domain: domain))
        SettingsService.save(settings)

        addVodTag = ""
        addVodDomain = ""
        addVodError = nil
        isShowingAddVodForm = false

        refreshSingleVod(vod)
    }

    func removeCustomVod(_ vod: VodItem) {
        guard vod.isCustom else { return }
        iranVods.removeAll { $0.id == vod.id }
        if let idx = settings.customIranVods.firstIndex(where: {
            $0.tag == vod.name && $0.domain.caseInsensitiveCompare(vod.website.host) == .orderedSame
        }) {
            settings.customIranVods.remove(at: idx)
        }
        SettingsService.save(settings)
    }

    // MARK: - Speed Test Logic

    func selectSpeedRoute(_ route: SpeedTestRoute) {
        guard !isSpeedTestRunning, speedRoute != route else { return }
        speedRoute = route
        let preview = SpeedTestService.defaultServerPreview(for: route)
        speedServerName = preview.name
        speedServerHost = preview.host
        resetSpeedTestDisplay()
    }

    func resetSpeedTestDisplay() {
        speedPhase = .idle
        targetGaugeMbps = 0
        speedChartSamples.removeAll()
        speedPhaseText = "Ready to test"
        speedGaugePhaseTag = "READY"
        speedGraphTitle = "Live Throughput Curve"
        speedGraphPeakText = ""
        speedErrorMessage = nil

        speedDownloadValue = "--"
        speedDownloadSub = "Peak: --"
        speedUploadValue = "--"
        speedUploadSub = "Peak: --"
        speedPingValue = "--"
        speedPingSub = "Latency"
        speedJitterValue = "--"
        speedJitterSub = "Stability"
        speedCamelMoodText = "Camel is resting on the dunes"
    }

    func toggleSpeedTest() {
        if isSpeedTestRunning {
            speedTestTask?.cancel()
            return
        }

        isSpeedTestRunning = true
        speedErrorMessage = nil
        targetGaugeMbps = 0
        speedChartSamples.removeAll()

        speedDownloadValue = "--"
        speedDownloadSub = "Peak: --"
        speedUploadValue = "--"
        speedUploadSub = "Peak: --"
        speedPingValue = "--"
        speedPingSub = "Measuring..."
        speedJitterValue = "--"
        speedJitterSub = "Measuring..."
        speedCamelMoodText = "Camel is warming up on the trail..."

        let route = speedRoute
        speedTestTask = Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await self.speedTest.runTest(route: route) { progress in
                    Task { @MainActor in
                        self.applySpeedProgress(progress)
                    }
                }
            } catch is CancellationError {
                self.speedPhase = .cancelled
                self.targetGaugeMbps = 0
                self.speedPhaseText = "Test cancelled"
                self.speedGaugePhaseTag = "STOPPED"
                self.speedCamelMoodText = "Camel stopped to catch a breath"
            } catch {
                self.speedPhase = .error
                self.targetGaugeMbps = 0
                self.speedPhaseText = "Test failed"
                self.speedGaugePhaseTag = "ERROR"
                self.speedErrorMessage = error.localizedDescription
                self.speedCamelMoodText = "Trail blocked — camel is resting"
            }
            self.isSpeedTestRunning = false
            self.speedTestTask = nil
        }
    }

    private func applySpeedProgress(_ p: SpeedTestProgress) {
        let phaseChanged = p.phase != speedPhase
        speedPhase = p.phase
        speedServerName = p.serverName
        speedServerHost = p.serverHost

        if let ping = p.pingMs {
            speedPingValue = String(format: "%.1f", ping).replacingOccurrences(of: ".0", with: "")
            switch ping {
            case ..<45: speedPingSub = "Excellent"
            case ..<100: speedPingSub = "Good"
            case ..<180: speedPingSub = "Fair"
            default: speedPingSub = "High latency"
            }
        }

        if let jitter = p.jitterMs {
            speedJitterValue = String(format: "%.1f", jitter).replacingOccurrences(of: ".0", with: "")
            switch jitter {
            case ..<10: speedJitterSub = "Very stable"
            case ..<25: speedJitterSub = "Stable"
            case ..<50: speedJitterSub = "Moderate"
            default: speedJitterSub = "Unstable"
            }
        }

        if let dl = p.downloadMbps {
            speedDownloadValue = String(format: "%.1f", dl)
            if let peak = p.downloadPeakMbps {
                speedDownloadSub = String(format: "Peak: %.1f Mbps", peak)
            } else {
                speedDownloadSub = "Measuring..."
            }
        }

        if let ul = p.uploadMbps {
            speedUploadValue = String(format: "%.1f", ul)
            if let peak = p.uploadPeakMbps {
                speedUploadSub = String(format: "Peak: %.1f Mbps", peak)
            } else {
                speedUploadSub = "Measuring..."
            }
        }

        switch p.phase {
        case .selectingServer:
            speedPhaseText = "Selecting best server..."
            speedGaugePhaseTag = "CONNECTING"
            targetGaugeMbps = 0

        case .ping:
            speedPhaseText = "Measuring ping & jitter..."
            speedGaugePhaseTag = "PING"
            targetGaugeMbps = 0
            speedCamelMoodText = "Camel is walking to the starting line..."

        case .download:
            if phaseChanged {
                speedChartSamples.removeAll()
                speedGraphTitle = "Download Throughput"
            }
            speedPhaseText = "Testing download speed..."
            speedGaugePhaseTag = "↓ DOWNLOAD"
            targetGaugeMbps = p.currentMbps
            speedChartSamples.append(p.currentMbps)
            if speedChartSamples.count > 60 { speedChartSamples.removeFirst() }
            speedGraphPeakText = p.downloadPeakMbps.map { String(format: "Peak %.1f Mbps", $0) } ?? ""
            updateCamelMood(mbps: p.currentMbps, isDownload: true)

        case .upload:
            if phaseChanged {
                speedChartSamples.removeAll()
                speedGraphTitle = "Upload Throughput"
            }
            speedPhaseText = "Testing upload speed..."
            speedGaugePhaseTag = "↑ UPLOAD"
            targetGaugeMbps = p.currentMbps
            speedChartSamples.append(p.currentMbps)
            if speedChartSamples.count > 60 { speedChartSamples.removeFirst() }
            speedGraphPeakText = p.uploadPeakMbps.map { String(format: "Peak %.1f Mbps", $0) } ?? ""
            updateCamelMood(mbps: p.currentMbps, isDownload: false)

        case .completed:
            speedPhaseText = "Speed test complete"
            speedGaugePhaseTag = "DONE"
            targetGaugeMbps = p.downloadMbps ?? 0
            if let dl = p.downloadMbps {
                speedCamelMoodText = String(format: "Great run! %.1f Mbps down — camel is resting", dl)
            } else {
                speedCamelMoodText = "Test complete — camel is resting"
            }
            if p.uploadMbps == nil {
                speedUploadValue = "N/A"
                speedUploadSub = "Download-only server"
            }

        case .error:
            speedPhaseText = "Server unreachable"
            speedGaugePhaseTag = "OFFLINE"
            targetGaugeMbps = 0
            speedErrorMessage = p.errorMessage ?? "Could not reach speed test server."
            speedCamelMoodText = "Trail unreachable — camel is resting"

        case .idle, .cancelled:
            break
        }
    }

    private func updateCamelMood(mbps: Double, isDownload: Bool) {
        let dir = isDownload ? "downloading" : "uploading"
        switch mbps {
        case ..<10: speedCamelMoodText = "Camel is strolling (\(dir))..."
        case ..<35: speedCamelMoodText = "Camel is trotting briskly (\(dir))!"
        case ..<90: speedCamelMoodText = "Camel is running fast (\(dir))!"
        default: speedCamelMoodText = "Camel is sprinting at full speed (\(dir))!"
        }
    }

    // MARK: - GitHub Updates

    func openGitHub() {
        guard let url = URL(string: UpdateService.repoUrl) else { return }
        NSWorkspace.shared.open(url)
    }

    func checkForUpdates() {
        guard !isUpdating else { return }
        isUpdating = true
        updateStatusBannerVisible = true
        showInstallUpdateButton = false
        updateStatusTone = .neutral
        updateStatusText = "Checking GitHub for updates..."

        Task {
            let result = await updater.checkForUpdates()
            latestUpdate = result
            updateStatusText = result.message

            switch result.status {
            case .upToDate:
                updateStatusTone = .online
            case .updateAvailable:
                updateStatusTone = .accent
                installUpdateButtonTitle = result.installerDownloadUrl == nil ? "Open Release" : "Download .dmg"
                isInstallButtonEnabled = true
                showInstallUpdateButton = true
            case .error:
                updateStatusTone = .offline
            case .noReleaseYet:
                updateStatusTone = .neutral
            }

            isUpdating = false
        }
    }

    func installOrOpenUpdate() {
        guard let update = latestUpdate, !isUpdating else { return }

        guard let dlUrl = update.installerDownloadUrl, !dlUrl.isEmpty else {
            if let releaseUrl = update.releaseUrl, let url = URL(string: releaseUrl) {
                NSWorkspace.shared.open(url)
            }
            return
        }

        isUpdating = true
        isInstallButtonEnabled = false
        updateStatusTone = .neutral
        updateStatusText = "Downloading update... 0%"

        Task {
            do {
                let dmgURL = try await updater.downloadInstaller(
                    from: dlUrl,
                    fileName: update.installerFileName ?? "FilterCheck-macOS-arm64.dmg"
                ) { percent in
                    Task { @MainActor in
                        self.updateStatusText = "Downloading update... \(percent)%"
                    }
                }
                updateStatusText = "Opening installer image..."
                updateStatusTone = .online
                NSWorkspace.shared.open(dmgURL)
            } catch {
                updateStatusTone = .offline
                updateStatusText = "Download failed. Try downloading manually from GitHub."
            }
            isUpdating = false
            isInstallButtonEnabled = true
        }
    }
}
