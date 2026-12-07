import Foundation
import os

public enum SpeedTestRoute: String, Sendable, Equatable {
    case realNet
    case iranAccess
}

public enum SpeedTestPhase: String, Sendable, Equatable {
    case idle
    case selectingServer
    case ping
    case download
    case upload
    case completed
    case cancelled
    case error
}

public struct SpeedTestProgress: Sendable, Equatable {
    public let phase: SpeedTestPhase
    public let serverName: String
    public let serverHost: String
    public let pingMs: Double?
    public let jitterMs: Double?
    public let currentMbps: Double
    public let downloadMbps: Double?
    public let downloadPeakMbps: Double?
    public let uploadMbps: Double?
    public let uploadPeakMbps: Double?
    public let phaseProgress: Double
    public let errorMessage: String?

    public init(
        phase: SpeedTestPhase,
        serverName: String,
        serverHost: String,
        pingMs: Double?,
        jitterMs: Double?,
        currentMbps: Double,
        downloadMbps: Double?,
        downloadPeakMbps: Double?,
        uploadMbps: Double?,
        uploadPeakMbps: Double?,
        phaseProgress: Double,
        errorMessage: String? = nil
    ) {
        self.phase = phase
        self.serverName = serverName
        self.serverHost = serverHost
        self.pingMs = pingMs
        self.jitterMs = jitterMs
        self.currentMbps = currentMbps
        self.downloadMbps = downloadMbps
        self.downloadPeakMbps = downloadPeakMbps
        self.uploadMbps = uploadMbps
        self.uploadPeakMbps = uploadPeakMbps
        self.phaseProgress = phaseProgress
        self.errorMessage = errorMessage
    }
}

public enum SpeedGaugeMath {
    /// Piecewise non-linear gauge mapping matching Windows MainWindow.xaml.cs
    public static func gaugeFraction(forMbps mbps: Double) -> Double {
        switch mbps {
        case ...0:
            return 0
        case ...10:
            return (mbps / 10.0) * 0.22
        case ...50:
            return 0.22 + ((mbps - 10.0) / 40.0) * 0.28
        case ...150:
            return 0.50 + ((mbps - 50.0) / 100.0) * 0.25
        case ...500:
            return 0.75 + ((mbps - 150.0) / 350.0) * 0.25
        default:
            return 1.0
        }
    }

    public static func computeJitter(_ samples: [Double]) -> Double {
        guard samples.count >= 2 else { return 0 }
        var sumDiff = 0.0
        for i in 1..<samples.count {
            sumDiff += abs(samples[i] - samples[i - 1])
        }
        return sumDiff / Double(samples.count - 1)
    }
}

public actor SpeedTestService {
    private struct ServerCandidate: Sendable {
        let displayName: String
        let host: String
        let pingUrl: String
        let downloadUrl: String
        let uploadUrl: String?
    }

    private static let realNetCandidates: [ServerCandidate] = [
        ServerCandidate(
            displayName: "Cloudflare Global Edge",
            host: "speed.cloudflare.com",
            pingUrl: "https://speed.cloudflare.com/__down?bytes=0",
            downloadUrl: "https://speed.cloudflare.com/__down?bytes=25000000",
            uploadUrl: "https://speed.cloudflare.com/__up"
        )
    ]

    private static let iranAccessCandidates: [ServerCandidate] = [
        ServerCandidate(
            displayName: "ArvanCloud Mirror (Tehran)",
            host: "mirror.arvancloud.ir",
            pingUrl: "https://mirror.arvancloud.ir/",
            downloadUrl: "https://mirror.arvancloud.ir/ubuntu/ls-lR.gz",
            uploadUrl: "https://mirror.arvancloud.ir/"
        ),
        ServerCandidate(
            displayName: "IranServer Mirror (Iran)",
            host: "mirror.iranserver.com",
            pingUrl: "https://mirror.iranserver.com/",
            downloadUrl: "https://mirror.iranserver.com/ubuntu/ls-lR.gz",
            uploadUrl: "https://aparat.com/"
        ),
        ServerCandidate(
            displayName: "ArvanCloud Debian Mirror (Tehran)",
            host: "mirror.arvancloud.ir",
            pingUrl: "https://mirror.arvancloud.ir/",
            downloadUrl: "https://mirror.arvancloud.ir/debian/ls-lR.gz",
            uploadUrl: "https://mirror.arvancloud.ir/"
        )
    ]

    public init() {}

    public static func defaultServerPreview(for route: SpeedTestRoute) -> (name: String, host: String) {
        let first = route == .realNet ? realNetCandidates[0] : iranAccessCandidates[0]
        return (first.displayName, first.host)
    }

    public func runTest(
        route: SpeedTestRoute,
        onProgress: @escaping @Sendable (SpeedTestProgress) -> Void
    ) async throws -> SpeedTestProgress {
        let candidates = route == .realNet ? Self.realNetCandidates : Self.iranAccessCandidates
        var serverName = candidates[0].displayName
        var serverHost = candidates[0].host

        onProgress(SpeedTestProgress(
            phase: .selectingServer,
            serverName: serverName,
            serverHost: serverHost,
            pingMs: nil,
            jitterMs: nil,
            currentMbps: 0,
            downloadMbps: nil,
            downloadPeakMbps: nil,
            uploadMbps: nil,
            uploadPeakMbps: nil,
            phaseProgress: 0.05
        ))

        let probeConfig = URLSessionConfiguration.ephemeral
        probeConfig.timeoutIntervalForRequest = 6.0
        probeConfig.timeoutIntervalForResource = 15.0
        probeConfig.httpMaximumConnectionsPerHost = 8
        probeConfig.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        probeConfig.urlCache = nil
        probeConfig.httpAdditionalHeaders = [
            "User-Agent": "FilterCheck/0.3.4 (Macintosh; arm64 Mac OS X 14_0)",
            "Cache-Control": "no-cache"
        ]

        let probeSession = URLSession(configuration: probeConfig)
        defer { probeSession.invalidateAndCancel() }

        // 1. Select best reachable server
        var selected: ServerCandidate?
        var edgePop: String?

        for candidate in candidates {
            try Task.checkCancellation()
            guard let url = URL(string: candidate.downloadUrl) else { continue }
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 5.0)
            req.httpMethod = "HEAD"

            do {
                let (_, resp) = try await probeSession.data(for: req)
                if let http = resp as? HTTPURLResponse, http.statusCode < 400 {
                    selected = candidate
                    if let ray = http.value(forHTTPHeaderField: "cf-ray"),
                       let pop = ray.split(separator: "-").last {
                        edgePop = String(pop).trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    }
                    break
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                continue
            }
        }

        guard let selected else {
            let err = SpeedTestProgress(
                phase: .error,
                serverName: serverName,
                serverHost: serverHost,
                pingMs: nil,
                jitterMs: nil,
                currentMbps: 0,
                downloadMbps: nil,
                downloadPeakMbps: nil,
                uploadMbps: nil,
                uploadPeakMbps: nil,
                phaseProgress: 0,
                errorMessage: route == .realNet
                    ? "Unable to reach RealNet speed test server. Check your connection or VPN."
                    : "Unable to reach IranAccess domestic mirror servers."
            )
            onProgress(err)
            return err
        }

        if let edgePop, !edgePop.isEmpty {
            serverName = "\(selected.displayName) (\(edgePop))"
        } else {
            serverName = selected.displayName
        }
        serverHost = selected.host

        // 2. Measure Ping & Jitter (1 warm-up + 6 measured)
        onProgress(SpeedTestProgress(
            phase: .ping,
            serverName: serverName,
            serverHost: serverHost,
            pingMs: nil,
            jitterMs: nil,
            currentMbps: 0,
            downloadMbps: nil,
            downloadPeakMbps: nil,
            uploadMbps: nil,
            uploadPeakMbps: nil,
            phaseProgress: 0.05
        ))

        var rttSamples: [Double] = []
        let pingAttempts = 7
        let clock = ContinuousClock()

        for i in 0..<pingAttempts {
            try Task.checkCancellation()
            let sep = selected.pingUrl.contains("?") ? "&" : "?"
            guard let url = URL(string: "\(selected.pingUrl)\(sep)_t=\(UInt64.random(in: 1...UInt64.max))") else {
                continue
            }
            var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 6.0)
            req.httpMethod = "GET"

            let start = clock.now
            do {
                _ = try await probeSession.data(for: req)
                let elapsed = start.duration(to: clock.now)
                let ms = Double(elapsed.components.seconds) * 1000.0 + Double(elapsed.components.attoseconds) / 1e15
                if i > 0 {
                    rttSamples.append(ms)
                    let livePing = rttSamples.reduce(0, +) / Double(rttSamples.count)
                    let liveJitter = SpeedGaugeMath.computeJitter(rttSamples)
                    onProgress(SpeedTestProgress(
                        phase: .ping,
                        serverName: serverName,
                        serverHost: serverHost,
                        pingMs: livePing,
                        jitterMs: liveJitter,
                        currentMbps: 0,
                        downloadMbps: nil,
                        downloadPeakMbps: nil,
                        uploadMbps: nil,
                        uploadPeakMbps: nil,
                        phaseProgress: Double(i) / Double(pingAttempts - 1)
                    ))
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                continue
            }
        }

        let finalPing: Double? = rttSamples.isEmpty
            ? nil
            : ((rttSamples.reduce(0, +) / Double(rttSamples.count)) * 10.0).rounded() / 10.0
        let finalJitter: Double? = rttSamples.count >= 2
            ? (SpeedGaugeMath.computeJitter(rttSamples) * 10.0).rounded() / 10.0
            : 0.0

        // 3. Download Phase (4 parallel zero-copy streams, 8.0s cap)
        let (dlAvg, dlPeak) = try await runDownloadPhase(
            downloadUrl: selected.downloadUrl,
            serverName: serverName,
            serverHost: serverHost,
            pingMs: finalPing,
            jitterMs: finalJitter,
            onProgress: onProgress
        )

        // 4. Upload Phase (2 parallel 2MB streams, 7.0s cap)
        var ulAvg: Double?
        var ulPeak: Double?
        if let uploadUrl = selected.uploadUrl, !uploadUrl.isEmpty {
            let ul = try await runUploadPhase(
                uploadUrl: uploadUrl,
                serverName: serverName,
                serverHost: serverHost,
                pingMs: finalPing,
                jitterMs: finalJitter,
                dlAvg: dlAvg,
                dlPeak: dlPeak,
                onProgress: onProgress
            )
            ulAvg = ul.avgMbps
            ulPeak = ul.peakMbps
        }

        let finalResult = SpeedTestProgress(
            phase: .completed,
            serverName: serverName,
            serverHost: serverHost,
            pingMs: finalPing,
            jitterMs: finalJitter,
            currentMbps: 0,
            downloadMbps: dlAvg,
            downloadPeakMbps: dlPeak,
            uploadMbps: ulAvg,
            uploadPeakMbps: ulPeak,
            phaseProgress: 1.0
        )
        onProgress(finalResult)
        return finalResult
    }

    // MARK: - Zero-Copy Parallel Download Phase

    private func runDownloadPhase(
        downloadUrl: String,
        serverName: String,
        serverHost: String,
        pingMs: Double?,
        jitterMs: Double?,
        onProgress: @escaping @Sendable (SpeedTestProgress) -> Void
    ) async throws -> (avgMbps: Double?, peakMbps: Double?) {
        let durationSec = 8.0
        let streamCount = 4

        let delegate = TransferMetricsDelegate(
            mode: .download,
            baseUrl: downloadUrl,
            payload: nil
        )
        let config = URLSessionConfiguration.ephemeral
        config.httpMaximumConnectionsPerHost = 8
        config.timeoutIntervalForRequest = 10
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        config.httpAdditionalHeaders = [
            "User-Agent": "FilterCheck/0.3.4 (Macintosh; arm64 Mac OS X 14_0)",
            "Cache-Control": "no-cache"
        ]
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer {
            delegate.stop()
            session.invalidateAndCancel()
        }

        onProgress(SpeedTestProgress(
            phase: .download,
            serverName: serverName,
            serverHost: serverHost,
            pingMs: pingMs,
            jitterMs: jitterMs,
            currentMbps: 0,
            downloadMbps: nil,
            downloadPeakMbps: nil,
            uploadMbps: nil,
            uploadPeakMbps: nil,
            phaseProgress: 0
        ))

        let clock = ContinuousClock()
        let start = clock.now
        delegate.startWorkers(count: streamCount, on: session)

        var prevBytes: Int64 = 0
        var prevTime = 0.0
        var smoothedMbps = 0.0
        var peakMbps = 0.0

        while true {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(110))

            let elapsed = start.duration(to: clock.now)
            let nowSec = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            let curBytes = delegate.totalBytes
            let dt = nowSec - prevTime

            if dt > 0.03 {
                let instMbps = (Double(curBytes - prevBytes) * 8.0) / (dt * 1_000_000.0)
                smoothedMbps = smoothedMbps <= 0.01 ? instMbps : (smoothedMbps * 0.65 + instMbps * 0.35)
                if nowSec > 0.6 && smoothedMbps > peakMbps {
                    peakMbps = smoothedMbps
                }

                let overallMbps = nowSec > 0.25 ? (Double(curBytes) * 8.0) / (nowSec * 1_000_000.0) : smoothedMbps
                onProgress(SpeedTestProgress(
                    phase: .download,
                    serverName: serverName,
                    serverHost: serverHost,
                    pingMs: pingMs,
                    jitterMs: jitterMs,
                    currentMbps: (smoothedMbps * 100.0).rounded() / 100.0,
                    downloadMbps: (overallMbps * 100.0).rounded() / 100.0,
                    downloadPeakMbps: (max(peakMbps, overallMbps) * 100.0).rounded() / 100.0,
                    uploadMbps: nil,
                    uploadPeakMbps: nil,
                    phaseProgress: min(1.0, max(0.0, nowSec / durationSec))
                ))

                prevBytes = curBytes
                prevTime = nowSec
            }

            if nowSec >= durationSec {
                break
            }
        }

        delegate.stop()
        session.invalidateAndCancel()
        try Task.checkCancellation()

        let finalElapsed = start.duration(to: clock.now)
        let elapsedSec = max(0.1, Double(finalElapsed.components.seconds) + Double(finalElapsed.components.attoseconds) / 1e18)
        let finalBytes = delegate.totalBytes
        guard finalBytes > 0 else { return (nil, nil) }

        let avgMbps = (((Double(finalBytes) * 8.0) / (elapsedSec * 1_000_000.0)) * 100.0).rounded() / 100.0
        let finalPeak = (max(peakMbps, avgMbps) * 100.0).rounded() / 100.0
        return (avgMbps, finalPeak)
    }

    // MARK: - Parallel Upload Phase

    private func runUploadPhase(
        uploadUrl: String,
        serverName: String,
        serverHost: String,
        pingMs: Double?,
        jitterMs: Double?,
        dlAvg: Double?,
        dlPeak: Double?,
        onProgress: @escaping @Sendable (SpeedTestProgress) -> Void
    ) async throws -> (avgMbps: Double?, peakMbps: Double?) {
        let durationSec = 7.0
        let streamCount = 2
        let payloadSize = 2 * 1024 * 1024 // 2 MB chunk per POST

        var payload = Data(count: payloadSize)
        payload.withUnsafeMutableBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return }
            arc4random_buf(base, payloadSize)
        }

        let delegate = TransferMetricsDelegate(
            mode: .upload,
            baseUrl: uploadUrl,
            payload: payload
        )
        let config = URLSessionConfiguration.ephemeral
        config.httpMaximumConnectionsPerHost = 6
        config.timeoutIntervalForRequest = 10
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        config.httpAdditionalHeaders = [
            "User-Agent": "FilterCheck/0.3.4 (Macintosh; arm64 Mac OS X 14_0)",
            "Cache-Control": "no-cache"
        ]
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer {
            delegate.stop()
            session.invalidateAndCancel()
        }

        onProgress(SpeedTestProgress(
            phase: .upload,
            serverName: serverName,
            serverHost: serverHost,
            pingMs: pingMs,
            jitterMs: jitterMs,
            currentMbps: 0,
            downloadMbps: dlAvg,
            downloadPeakMbps: dlPeak,
            uploadMbps: nil,
            uploadPeakMbps: nil,
            phaseProgress: 0
        ))

        let clock = ContinuousClock()
        let start = clock.now
        delegate.startWorkers(count: streamCount, on: session)

        var prevBytes: Int64 = 0
        var prevTime = 0.0
        var smoothedMbps = 0.0
        var peakMbps = 0.0

        while true {
            try Task.checkCancellation()
            try await Task.sleep(for: .milliseconds(110))

            let elapsed = start.duration(to: clock.now)
            let nowSec = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
            let curBytes = delegate.totalBytes
            let dt = nowSec - prevTime

            if dt > 0.03 {
                let instMbps = (Double(curBytes - prevBytes) * 8.0) / (dt * 1_000_000.0)
                smoothedMbps = smoothedMbps <= 0.01 ? instMbps : (smoothedMbps * 0.65 + instMbps * 0.35)
                if nowSec > 0.6 && smoothedMbps > peakMbps {
                    peakMbps = smoothedMbps
                }

                let overallMbps = nowSec > 0.25 ? (Double(curBytes) * 8.0) / (nowSec * 1_000_000.0) : smoothedMbps
                onProgress(SpeedTestProgress(
                    phase: .upload,
                    serverName: serverName,
                    serverHost: serverHost,
                    pingMs: pingMs,
                    jitterMs: jitterMs,
                    currentMbps: (smoothedMbps * 100.0).rounded() / 100.0,
                    downloadMbps: dlAvg,
                    downloadPeakMbps: dlPeak,
                    uploadMbps: (overallMbps * 100.0).rounded() / 100.0,
                    uploadPeakMbps: (max(peakMbps, overallMbps) * 100.0).rounded() / 100.0,
                    phaseProgress: min(1.0, max(0.0, nowSec / durationSec))
                ))

                prevBytes = curBytes
                prevTime = nowSec
            }

            if nowSec >= durationSec || delegate.isUploadRejected {
                break
            }
        }

        delegate.stop()
        session.invalidateAndCancel()
        try Task.checkCancellation()

        let finalElapsed = start.duration(to: clock.now)
        let elapsedSec = max(0.1, Double(finalElapsed.components.seconds) + Double(finalElapsed.components.attoseconds) / 1e18)
        let finalBytes = delegate.totalBytes
        guard finalBytes > 0 else { return (nil, nil) }

        let avgMbps = (((Double(finalBytes) * 8.0) / (elapsedSec * 1_000_000.0)) * 100.0).rounded() / 100.0
        let finalPeak = (max(peakMbps, avgMbps) * 100.0).rounded() / 100.0
        return (avgMbps, finalPeak)
    }
}

/// Wire-speed URLSession delegate counting bytes in O(1) via unfair lock without retaining payloads.
private final class TransferMetricsDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    enum Mode {
        case download
        case upload
    }

    private let mode: Mode
    private let baseUrl: String
    private let payload: Data?

    private let byteCounter = OSAllocatedUnfairLock<Int64>(initialState: 0)
    private let stateLock = OSAllocatedUnfairLock<(stopped: Bool, rejected: Bool)>(initialState: (false, false))

    init(mode: Mode, baseUrl: String, payload: Data?) {
        self.mode = mode
        self.baseUrl = baseUrl
        self.payload = payload
    }

    var totalBytes: Int64 {
        byteCounter.withLock { $0 }
    }

    var isUploadRejected: Bool {
        stateLock.withLock { $0.rejected }
    }

    func stop() {
        stateLock.withLock { $0.stopped = true }
    }

    func startWorkers(count: Int, on session: URLSession) {
        for _ in 0..<count {
            spawnTask(on: session)
        }
    }

    private func spawnTask(on session: URLSession) {
        let shouldContinue = stateLock.withLock { !$0.stopped && !$0.rejected }
        guard shouldContinue else { return }

        let sep = baseUrl.contains("?") ? "&" : "?"
        let key = mode == .download ? "_r" : "_u"
        guard let url = URL(string: "\(baseUrl)\(sep)\(key)=\(UInt64.random(in: 1...UInt64.max))") else {
            return
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 10)
        switch mode {
        case .download:
            request.httpMethod = "GET"
            session.dataTask(with: request).resume()
        case .upload:
            request.httpMethod = "POST"
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            session.uploadTask(with: request, from: payload ?? Data()).resume()
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard mode == .download else { return }
        let count = Int64(data.count)
        byteCounter.withLock { $0 += count }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        guard mode == .upload else { return }
        byteCounter.withLock { $0 += bytesSent }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if mode == .upload, let http = task.response as? HTTPURLResponse,
           http.statusCode == 405 || http.statusCode == 413 {
            stateLock.withLock { $0.rejected = true }
            return
        }
        if mode == .download, let http = task.response as? HTTPURLResponse, http.statusCode >= 400 {
            return
        }
        spawnTask(on: session)
    }
}
