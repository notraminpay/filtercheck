import Darwin
import Foundation
import Network
import os

public struct ConnectivityResult: Sendable, Equatable {
    public let isOnline: Bool
    public let pingMs: Int?
    public let reason: String?

    public init(isOnline: Bool, pingMs: Int?, reason: String? = nil) {
        self.isOnline = isOnline
        self.pingMs = pingMs
        self.reason = reason
    }
}

public enum AiSanctionStatus: Sendable, Equatable {
    case clean
    case restricted403
    case offline
}

public struct AiSanctionProbeResult: Sendable, Equatable {
    public let url: String
    public let status: AiSanctionStatus
    public let statusCode: Int?
    public let pingMs: Int?
    public let reason: String?

    public init(
        url: String,
        status: AiSanctionStatus,
        statusCode: Int?,
        pingMs: Int?,
        reason: String? = nil
    ) {
        self.url = url
        self.status = status
        self.statusCode = statusCode
        self.pingMs = pingMs
        self.reason = reason
    }
}

public struct NetworkIdentity: Sendable, Equatable {
    public let success: Bool
    public let ipAddress: String
    public let location: String
    public let countryCode: String
    public let isp: String

    public init(
        success: Bool,
        ipAddress: String,
        location: String,
        countryCode: String,
        isp: String
    ) {
        self.success = success
        self.ipAddress = ipAddress
        self.location = location
        self.countryCode = countryCode
        self.isp = isp
    }
}

public actor ConnectivityService {
    public static let timeoutSeconds: TimeInterval = 5.0
    public static let blockpagePrefix = "10.10.34."
    private static let userAgent = "FilterCheck/0.3.4 (Macintosh; arm64 Mac OS X 14_0)"

    private let probeQueue = DispatchQueue(
        label: "com.camelutilities.filtercheck.probe",
        qos: .userInitiated,
        attributes: .concurrent
    )

    public init() {}

    public static func isSinkholeAddress(_ ip: String) -> Bool {
        ip.hasPrefix(blockpagePrefix)
    }

    public static func countryCodeToFlag(_ code: String) -> String {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard trimmed.count == 2 else { return "" }
        var scalars: [UnicodeScalar] = []
        for scalar in trimmed.unicodeScalars {
            guard scalar.value >= 65 && scalar.value <= 90 else { return "" }
            guard let flagScalar = UnicodeScalar(0x1F1E6 + (scalar.value - 65)) else { return "" }
            scalars.append(flagScalar)
        }
        return String(String.UnicodeScalarView(scalars))
    }

    public static func formatLocation(city: String, country: String, countryCode: String) -> String {
        let flag = countryCodeToFlag(countryCode)
        let parts = [city, country]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let place = parts.isEmpty ? "Unknown location" : parts.joined(separator: ", ")
        return flag.isEmpty ? place : "\(flag)  \(place)"
    }

    public func checkHost(_ target: String) async -> ConnectivityResult {
        if DomainValidator.isIPAddress(target) {
            if Self.isSinkholeAddress(target) {
                return ConnectivityResult(isOnline: false, pingMs: nil, reason: "Blocked")
            }
            return await probeIP(target)
        }

        // 1. DNS lookup (catches DNS poisoning / filtering sinkholes early)
        let addresses = await resolveDNS(host: target)
        guard !addresses.isEmpty else {
            return ConnectivityResult(isOnline: false, pingMs: nil, reason: "DNS failed")
        }
        if addresses.contains(where: { Self.isSinkholeAddress($0) }) {
            return ConnectivityResult(isOnline: false, pingMs: nil, reason: "Blocked (DNS)")
        }

        // 2. Primary HTTPS probe (measures TCP RTT + verifies TLS/HTTP reachability)
        let httpsResult = await probeHTTP(scheme: "https", host: target)
        if httpsResult.isOnline {
            return httpsResult
        }

        // 3. Fallback to HTTP only if port 443 explicitly refused connection
        if httpsResult.reason == "ECONNREFUSED" {
            return await probeHTTP(scheme: "http", host: target)
        }

        return httpsResult
    }

    // MARK: - DNS Resolution (POSIX getaddrinfo on concurrent queue)

    private func resolveDNS(host: String) async -> [String] {
        await withCheckedContinuation { continuation in
            probeQueue.async {
                var hints = addrinfo()
                hints.ai_socktype = SOCK_STREAM
                hints.ai_family = AF_UNSPEC

                var resultPtr: UnsafeMutablePointer<addrinfo>?
                let status = getaddrinfo(host, nil, &hints, &resultPtr)
                guard status == 0, let first = resultPtr else {
                    continuation.resume(returning: [])
                    return
                }
                defer { freeaddrinfo(first) }

                var ips: [String] = []
                var current: UnsafeMutablePointer<addrinfo>? = first
                while let ptr = current {
                    let info = ptr.pointee
                    if let addr = info.ai_addr {
                        var buffer = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
                        if info.ai_family == AF_INET {
                            var sin = addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr }
                            if inet_ntop(AF_INET, &sin, &buffer, socklen_t(INET6_ADDRSTRLEN)) != nil {
                                ips.append(String(cString: buffer))
                            }
                        } else if info.ai_family == AF_INET6 {
                            var sin6 = addr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr }
                            if inet_ntop(AF_INET6, &sin6, &buffer, socklen_t(INET6_ADDRSTRLEN)) != nil {
                                ips.append(String(cString: buffer))
                            }
                        }
                    }
                    current = info.ai_next
                }
                continuation.resume(returning: ips)
            }
        }
    }

    // MARK: - Raw IP Probe (Unprivileged macOS DGRAM ICMP + NWConnection TCP:443 Fallback)

    private func probeIP(_ ip: String) async -> ConnectivityResult {
        if DomainValidator.isIPv4(ip), let icmpMs = await icmpPingIPv4(ip) {
            return ConnectivityResult(isOnline: true, pingMs: icmpMs)
        }

        if let tcpMs = await tcpConnectProbe(ip: ip, port: 443) {
            return ConnectivityResult(isOnline: true, pingMs: tcpMs)
        }

        return ConnectivityResult(isOnline: false, pingMs: nil, reason: "Unreachable")
    }

    /// Uses macOS's native non-privileged SOCK_DGRAM + IPPROTO_ICMP socket (no root / no subprocess).
    private func icmpPingIPv4(_ ip: String) async -> Int? {
        await withCheckedContinuation { continuation in
            probeQueue.async {
                let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_ICMP)
                guard fd >= 0 else {
                    continuation.resume(returning: nil)
                    return
                }
                defer { close(fd) }

                var tv = timeval(tv_sec: Int(Self.timeoutSeconds), tv_usec: 0)
                _ = setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
                _ = setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

                var dest = sockaddr_in()
                dest.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
                dest.sin_family = sa_family_t(AF_INET)
                guard ip.withCString({ inet_pton(AF_INET, $0, &dest.sin_addr) }) == 1 else {
                    continuation.resume(returning: nil)
                    return
                }

                // 16-byte ICMP Echo Request packet (8-byte header + 8-byte payload)
                var packet = [UInt8](repeating: 0, count: 16)
                let identifier = UInt16.random(in: 1...UInt16.max)
                let sequence: UInt16 = 1
                packet[0] = 8 // ICMP_ECHO
                packet[1] = 0 // Code 0
                packet[4] = UInt8(identifier >> 8)
                packet[5] = UInt8(identifier & 0xFF)
                packet[6] = UInt8(sequence >> 8)
                packet[7] = UInt8(sequence & 0xFF)
                let checksum = Self.icmpChecksum(packet)
                packet[2] = UInt8(checksum >> 8)
                packet[3] = UInt8(checksum & 0xFF)

                let clock = ContinuousClock()
                let start = clock.now

                let sent = withUnsafePointer(to: &dest) { destPtr in
                    destPtr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
                        sendto(fd, packet, packet.count, 0, saPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
                    }
                }
                guard sent == packet.count else {
                    continuation.resume(returning: nil)
                    return
                }

                var reply = [UInt8](repeating: 0, count: 128)
                let received = recvfrom(fd, &reply, reply.count, 0, nil, nil)
                let elapsed = start.duration(to: clock.now)

                guard received >= 8 else {
                    continuation.resume(returning: nil)
                    return
                }

                // Darwin SOCK_DGRAM ICMP replies include the IPv4 header (20+ bytes)
                let icmpOffset: Int
                if (reply[0] & 0xF0) == 0x40 {
                    icmpOffset = Int(reply[0] & 0x0F) * 4
                } else {
                    icmpOffset = 0
                }

                guard received >= icmpOffset + 8, reply[icmpOffset] == 0 else {
                    continuation.resume(returning: nil)
                    return
                }

                let ms = max(1, Int((Double(elapsed.components.seconds) * 1000.0 + Double(elapsed.components.attoseconds) / 1e15).rounded()))
                continuation.resume(returning: ms)
            }
        }
    }

    private static func icmpChecksum(_ bytes: [UInt8]) -> UInt16 {
        var sum: UInt32 = 0
        var idx = 0
        while idx + 1 < bytes.count {
            let word = (UInt32(bytes[idx]) << 8) | UInt32(bytes[idx + 1])
            sum += word
            idx += 2
        }
        if idx < bytes.count {
            sum += UInt32(bytes[idx]) << 8
        }
        while (sum >> 16) != 0 {
            sum = (sum & 0xFFFF) + (sum >> 16)
        }
        return ~UInt16(sum & 0xFFFF)
    }

    private func tcpConnectProbe(ip: String, port: UInt16) async -> Int? {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return nil }
        let host = NWEndpoint.Host(ip)
        let params = NWParameters.tcp
        if let tcpOptions = params.defaultProtocolStack.transportProtocol as? NWProtocolTCP.Options {
            tcpOptions.noDelay = true
            tcpOptions.connectionTimeout = Int(Self.timeoutSeconds)
        }

        let connection = NWConnection(host: host, port: nwPort, using: params)
        let queue = probeQueue
        let clock = ContinuousClock()
        let start = clock.now

        return await withCheckedContinuation { continuation in
            let resumed = OSAllocatedUnfairLock(initialState: false)
            let finish: @Sendable (Int?) -> Void = { value in
                let shouldResume = resumed.withLock { state -> Bool in
                    guard !state else { return false }
                    state = true
                    return true
                }
                if shouldResume {
                    connection.stateUpdateHandler = nil
                    connection.cancel()
                    continuation.resume(returning: value)
                }
            }

            let timeoutWork = DispatchWorkItem { finish(nil) }
            queue.asyncAfter(deadline: .now() + Self.timeoutSeconds, execute: timeoutWork)

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    timeoutWork.cancel()
                    let elapsed = start.duration(to: clock.now)
                    let ms = max(1, Int((Double(elapsed.components.seconds) * 1000.0 + Double(elapsed.components.attoseconds) / 1e15).rounded()))
                    finish(ms)
                case .failed, .cancelled:
                    timeoutWork.cancel()
                    finish(nil)
                default:
                    break
                }
            }
            connection.start(queue: queue)
        }
    }

    // MARK: - HTTPS / HTTP Probe (URLSessionTaskMetrics TCP RTT + Blockpage Check)

    private func probeHTTP(scheme: String, host: String) async -> ConnectivityResult {
        guard let url = URL(string: "\(scheme)://\(host)/") else {
            return ConnectivityResult(isOnline: false, pingMs: nil, reason: "Invalid URL")
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = Self.timeoutSeconds
        config.timeoutIntervalForResource = Self.timeoutSeconds
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.httpAdditionalHeaders = [
            "User-Agent": Self.userAgent,
            "Connection": "close"
        ]

        let delegate = ProbeSessionDelegate()
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: Self.timeoutSeconds)
        request.httpMethod = "HEAD"

        let clock = ContinuousClock()
        let start = clock.now

        do {
            let (_, response) = try await session.data(for: request)
            let totalElapsed = start.duration(to: clock.now)

            if let httpResponse = response as? HTTPURLResponse {
                let location = httpResponse.value(forHTTPHeaderField: "Location") ?? ""
                if location.contains(Self.blockpagePrefix) {
                    return ConnectivityResult(isOnline: false, pingMs: nil, reason: "Filtered")
                }
            }

            let fallbackMs = max(1, Int((Double(totalElapsed.components.seconds) * 1000.0 + Double(totalElapsed.components.attoseconds) / 1e15).rounded()))
            let pingMs = delegate.tcpRttMs ?? fallbackMs
            return ConnectivityResult(isOnline: true, pingMs: pingMs)
        } catch let urlError as URLError {
            if urlError.code == .cannotConnectToHost {
                return ConnectivityResult(isOnline: false, pingMs: nil, reason: "ECONNREFUSED")
            }
            if urlError.code == .timedOut || urlError.code == .cancelled {
                return ConnectivityResult(isOnline: false, pingMs: nil, reason: "Timed out")
            }
            return ConnectivityResult(isOnline: false, pingMs: nil, reason: "Unreachable")
        } catch {
            return ConnectivityResult(isOnline: false, pingMs: nil, reason: "Unreachable")
        }
    }

    // MARK: - AI Sanctions / 403 Restriction Probe

    public func checkAiSanction(url urlString: String) async -> AiSanctionProbeResult {
        guard let url = URL(string: urlString), let host = url.host, !host.isEmpty else {
            return AiSanctionProbeResult(
                url: urlString,
                status: .offline,
                statusCode: nil,
                pingMs: nil,
                reason: "Invalid URL"
            )
        }

        // Quick DNS sinkhole check (still proceed if DNS returns empty, e.g., when a proxy resolves remotely)
        let addresses = await resolveDNS(host: host)
        if addresses.contains(where: { Self.isSinkholeAddress($0) }) {
            return AiSanctionProbeResult(
                url: urlString,
                status: .offline,
                statusCode: nil,
                pingMs: nil,
                reason: "Blocked (DNS)"
            )
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = Self.timeoutSeconds
        config.timeoutIntervalForResource = Self.timeoutSeconds
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
            "Accept-Language": "en-US,en;q=0.9",
            "Connection": "close"
        ]

        let delegate = ProbeSessionDelegate()
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        var request = URLRequest(
            url: url,
            cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
            timeoutInterval: Self.timeoutSeconds
        )
        request.httpMethod = "GET"

        let clock = ContinuousClock()
        let start = clock.now

        do {
            let (_, response) = try await session.bytes(for: request)
            let elapsed = start.duration(to: clock.now)
            let pingMs = max(1, Int((Double(elapsed.components.seconds) * 1000.0 + Double(elapsed.components.attoseconds) / 1e15).rounded()))

            guard let httpResponse = response as? HTTPURLResponse else {
                return AiSanctionProbeResult(
                    url: urlString,
                    status: .offline,
                    statusCode: nil,
                    pingMs: nil,
                    reason: "Invalid response"
                )
            }

            let code = httpResponse.statusCode
            let location = httpResponse.value(forHTTPHeaderField: "Location") ?? ""
            let lowerLocation = location.lowercased()

            if location.contains(Self.blockpagePrefix) {
                return AiSanctionProbeResult(
                    url: urlString,
                    status: .offline,
                    statusCode: code,
                    pingMs: nil,
                    reason: "Filtered"
                )
            }

            if code == 403 || code == 451 {
                return AiSanctionProbeResult(
                    url: urlString,
                    status: .restricted403,
                    statusCode: code,
                    pingMs: pingMs,
                    reason: "HTTP \(code)"
                )
            }

            if (300..<400).contains(code),
               (lowerLocation.contains("unsupported") ||
                lowerLocation.contains("not-available") ||
                (lowerLocation.contains("region") && lowerLocation.contains("unavailable")) ||
                lowerLocation.contains("sorry/index")) {
                return AiSanctionProbeResult(
                    url: urlString,
                    status: .restricted403,
                    statusCode: code,
                    pingMs: pingMs,
                    reason: "Region restricted"
                )
            }

            if (200..<400).contains(code) {
                return AiSanctionProbeResult(
                    url: urlString,
                    status: .clean,
                    statusCode: code,
                    pingMs: pingMs,
                    reason: "HTTP \(code)"
                )
            }

            return AiSanctionProbeResult(
                url: urlString,
                status: .offline,
                statusCode: code,
                pingMs: pingMs,
                reason: "HTTP \(code)"
            )
        } catch let urlError as URLError {
            let reason = (urlError.code == .timedOut || urlError.code == .cancelled) ? "Timed out" : "Unreachable"
            return AiSanctionProbeResult(
                url: urlString,
                status: .offline,
                statusCode: nil,
                pingMs: nil,
                reason: reason
            )
        } catch {
            return AiSanctionProbeResult(
                url: urlString,
                status: .offline,
                statusCode: nil,
                pingMs: nil,
                reason: "Unreachable"
            )
        }
    }

    // MARK: - Public IP & Network Identity

    public func getNetworkIdentity() async -> NetworkIdentity {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5.0
        config.timeoutIntervalForResource = 5.0
        config.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        config.httpAdditionalHeaders = ["User-Agent": "FilterCheck/0.3.4"]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        // 1. ipwho.is (HTTPS, clean JSON)
        if let url = URL(string: "https://ipwho.is/"),
           let (data, _) = try? await session.data(from: url),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           (json["success"] as? Bool) == true,
           let ip = json["ip"] as? String, !ip.isEmpty {
            let city = json["city"] as? String ?? ""
            let country = json["country"] as? String ?? ""
            let code = json["country_code"] as? String ?? ""
            let isp = (json["connection"] as? [String: Any])?["isp"] as? String ?? ""
            return NetworkIdentity(
                success: true,
                ipAddress: ip,
                location: Self.formatLocation(city: city, country: country, countryCode: code),
                countryCode: code,
                isp: isp
            )
        }

        // 2. ip-api.com (HTTP fallback, reliable on restricted networks)
        if let url = URL(string: "http://ip-api.com/json/?fields=status,country,countryCode,city,isp,query"),
           let (data, _) = try? await session.data(from: url),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           (json["status"] as? String) == "success",
           let ip = json["query"] as? String, !ip.isEmpty {
            let city = json["city"] as? String ?? ""
            let country = json["country"] as? String ?? ""
            let code = json["countryCode"] as? String ?? ""
            let isp = json["isp"] as? String ?? ""
            return NetworkIdentity(
                success: true,
                ipAddress: ip,
                location: Self.formatLocation(city: city, country: country, countryCode: code),
                countryCode: code,
                isp: isp
            )
        }

        // 3. ipify.org (IP-only fallback)
        if let url = URL(string: "https://api.ipify.org?format=json"),
           let (data, _) = try? await session.data(from: url),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let ip = json["ip"] as? String, !ip.isEmpty {
            return NetworkIdentity(
                success: true,
                ipAddress: ip,
                location: "Location unavailable",
                countryCode: "",
                isp: ""
            )
        }

        return NetworkIdentity(
            success: false,
            ipAddress: "Unavailable",
            location: "Unable to detect location",
            countryCode: "",
            isp: ""
        )
    }
}

private final class ProbeSessionDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let rttStorage = OSAllocatedUnfairLock<Int?>(initialState: nil)

    var tcpRttMs: Int? {
        rttStorage.withLock { $0 }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        // Never follow redirects so we can detect 10.10.34.* filtering blockpages
        completionHandler(nil)
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didFinishCollecting metrics: URLSessionTaskMetrics
    ) {
        guard let tx = metrics.transactionMetrics.last,
              let start = tx.connectStartDate,
              let end = tx.connectEndDate else { return }

        // Exclude TLS handshake time when secureConnectionStartDate is available to match TCP RTT
        let tcpEnd = tx.secureConnectionStartDate ?? end
        let durationMs = tcpEnd.timeIntervalSince(start) * 1000.0
        if durationMs > 0 {
            let rounded = max(1, Int(durationMs.rounded()))
            rttStorage.withLock { $0 = rounded }
        }
    }
}
