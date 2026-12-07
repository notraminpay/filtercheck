import Foundation
import Observation

public enum ServerStatus: String, Sendable, Equatable {
    case testing
    case online
    case offline
}

public enum LatencyQuality: Sendable, Equatable {
    case none
    case fast      // < 80 ms (green)
    case moderate  // 80 - 200 ms (neutral / accent)
    case slow      // > 200 ms (amber)
}

public struct SparklinePoint: Equatable, Sendable {
    public let x: Double
    public let y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct SparklineData: Equatable, Sendable {
    public let linePoints: [SparklinePoint]
    public let fillPoints: [SparklinePoint]
    public let tooltip: String

    public var hasHistory: Bool { !linePoints.isEmpty }

    public static let empty = SparklineData(
        linePoints: [],
        fillPoints: [],
        tooltip: "No ping history yet"
    )

    public static func build(
        from history: [Int?],
        width: Double = 64.0,
        height: Double = 20.0
    ) -> SparklineData {
        guard !history.isEmpty else { return .empty }

        let onlineValues = history.compactMap { $0 }
        let minVal = Double(onlineValues.min() ?? 0)
        let maxVal = Double(onlineValues.max() ?? 100)
        let range = max(20.0, maxVal - minVal)
        let topPad = 2.5
        let bottomPad = 2.5
        let usableH = height - topPad - bottomPad

        func mapY(_ val: Int?) -> Double {
            guard let val else {
                return height - 1.5 // Offline drops to baseline
            }
            if onlineValues.count == 1 || (maxVal - minVal) < 2.0 {
                return height * 0.45
            }
            let normalized = (Double(val) - minVal) / range
            return height - bottomPad - (normalized * usableH)
        }

        var linePts: [SparklinePoint] = []
        if history.count == 1 {
            let y = mapY(history[0])
            linePts.append(SparklinePoint(x: 0, y: y))
            linePts.append(SparklinePoint(x: width, y: y))
        } else {
            let stepX = width / Double(history.count - 1)
            linePts.reserveCapacity(history.count)
            for (index, value) in history.enumerated() {
                linePts.append(SparklinePoint(x: Double(index) * stepX, y: mapY(value)))
            }
        }

        var fillPts: [SparklinePoint] = []
        fillPts.reserveCapacity(linePts.count + 2)
        fillPts.append(SparklinePoint(x: 0, y: height))
        fillPts.append(contentsOf: linePts)
        fillPts.append(SparklinePoint(x: width, y: height))

        let summary = history
            .map { value in value.map { "\($0)ms" } ?? "Off" }
            .joined(separator: " → ")

        return SparklineData(
            linePoints: linePts,
            fillPoints: fillPts,
            tooltip: "Ping history (\(history.count)): \(summary)"
        )
    }
}

@Observable
@MainActor
public final class ServerItem: Identifiable {
    public static let maxHistory = 12

    public let id = UUID()
    public let host: String
    public let pingTargetOverride: String?
    public let displayName: String
    public let showHostSubtitle: Bool
    public let isCustom: Bool

    public private(set) var history: [Int?] = []
    public var status: ServerStatus = .testing
    public var pingMs: Int?
    public private(set) var sparkline: SparklineData = .empty

    public var effectivePingTarget: String {
        if let override = pingTargetOverride, !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return override
        }
        return host
    }

    public init(
        host: String,
        pingTargetOverride: String? = nil,
        displayName: String,
        showHostSubtitle: Bool = false,
        isCustom: Bool = false
    ) {
        self.host = host
        self.pingTargetOverride = pingTargetOverride
        self.displayName = displayName
        self.showHostSubtitle = showHostSubtitle
        self.isCustom = isCustom
    }

    public func beginTesting() {
        status = .testing
        pingMs = nil
    }

    public func recordResult(isOnline: Bool, pingMs: Int?) {
        status = isOnline ? .online : .offline
        self.pingMs = pingMs

        history.append(isOnline ? pingMs : nil)
        if history.count > Self.maxHistory {
            history.removeFirst(history.count - Self.maxHistory)
        }

        sparkline = SparklineData.build(from: history)
    }

    public var isTesting: Bool { status == .testing }
    public var isNotTesting: Bool { status != .testing }
    public var isOnline: Bool { status == .online }
    public var isOffline: Bool { status == .offline }

    public var latencyQuality: LatencyQuality {
        guard status == .online, let pingMs else { return .none }
        if pingMs < 80 { return .fast }
        if pingMs <= 200 { return .moderate }
        return .slow
    }

    public var statusText: String {
        switch status {
        case .online: return "Online"
        case .offline: return "Offline"
        case .testing: return "Testing"
        }
    }

    public var pingText: String {
        switch status {
        case .testing:
            return "..."
        case .online:
            if let pingMs { return "\(pingMs) ms" }
            return "-- ms"
        case .offline:
            return "-- ms"
        }
    }
}
