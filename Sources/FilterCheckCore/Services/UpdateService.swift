import Foundation
import os

public enum UpdateCheckStatus: Sendable, Equatable {
    case upToDate
    case updateAvailable
    case noReleaseYet
    case error
}

public struct SemanticVersion: Comparable, Sendable, Equatable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init(major: Int, minor: Int, patch: Int) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    public init?(parsing raw: String) {
        var clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.hasPrefix("v") || clean.hasPrefix("V") {
            clean = String(clean.dropFirst())
        }
        if let dashIdx = clean.firstIndex(of: "-") {
            clean = String(clean[..<dashIdx])
        }
        let parts = clean.split(separator: ".").compactMap { Int($0) }
        guard parts.count >= 2 else { return nil }
        self.major = parts[0]
        self.minor = parts[1]
        self.patch = parts.count >= 3 ? parts[2] : 0
    }

    public static func extracting(from raw: String?) -> SemanticVersion? {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        if let direct = SemanticVersion(parsing: raw) {
            return direct
        }
        guard let regex = try? NSRegularExpression(pattern: #"(?i)v?(\d+\.\d+(?:\.\d+)?)"#) else {
            return nil
        }
        let range = NSRange(raw.startIndex..., in: raw)
        guard let match = regex.firstMatch(in: raw, options: [], range: range),
              match.numberOfRanges > 1,
              let versionRange = Range(match.range(at: 1), in: raw) else {
            return nil
        }
        return SemanticVersion(parsing: String(raw[versionRange]))
    }

    public var description: String {
        "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

public struct UpdateCheckResult: Sendable, Equatable {
    public let status: UpdateCheckStatus
    public let latestVersion: String?
    public let releaseUrl: String?
    public let installerDownloadUrl: String?
    public let installerFileName: String?
    public let message: String

    public init(
        status: UpdateCheckStatus,
        latestVersion: String?,
        releaseUrl: String?,
        installerDownloadUrl: String?,
        installerFileName: String?,
        message: String
    ) {
        self.status = status
        self.latestVersion = latestVersion
        self.releaseUrl = releaseUrl
        self.installerDownloadUrl = installerDownloadUrl
        self.installerFileName = installerFileName
        self.message = message
    }
}

public actor UpdateService {
    public static let repoUrl = "https://github.com/notraminpay/filtercheck"
    private static let latestReleaseApiUrl = "https://api.github.com/repos/notraminpay/filtercheck/releases/latest"
    public static let currentVersion = SemanticVersion(major: 0, minor: 3, patch: 4)

    public init() {}

    public func checkForUpdates() async -> UpdateCheckResult {
        guard let url = URL(string: Self.latestReleaseApiUrl) else {
            return UpdateCheckResult(
                status: .error,
                latestVersion: nil,
                releaseUrl: nil,
                installerDownloadUrl: nil,
                installerFileName: nil,
                message: "Invalid release endpoint."
            )
        }

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.httpAdditionalHeaders = [
            "User-Agent": "FilterCheck/\(Self.currentVersion)",
            "Accept": "application/vnd.github+json"
        ]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse else {
                return UpdateCheckResult(
                    status: .error,
                    latestVersion: nil,
                    releaseUrl: nil,
                    installerDownloadUrl: nil,
                    installerFileName: nil,
                    message: "Unexpected response from GitHub."
                )
            }

            if http.statusCode == 404 {
                return UpdateCheckResult(
                    status: .noReleaseYet,
                    latestVersion: Self.currentVersion.description,
                    releaseUrl: "\(Self.repoUrl)/releases",
                    installerDownloadUrl: nil,
                    installerFileName: nil,
                    message: "You're on v\(Self.currentVersion) (no GitHub release published yet)."
                )
            }

            guard (200..<300).contains(http.statusCode) else {
                return UpdateCheckResult(
                    status: .error,
                    latestVersion: nil,
                    releaseUrl: nil,
                    installerDownloadUrl: nil,
                    installerFileName: nil,
                    message: "GitHub returned status \(http.statusCode). Please try again later."
                )
            }

            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return UpdateCheckResult(
                    status: .error,
                    latestVersion: nil,
                    releaseUrl: nil,
                    installerDownloadUrl: nil,
                    installerFileName: nil,
                    message: "Unable to parse GitHub release metadata."
                )
            }

            let rawTag = root["tag_name"] as? String ?? ""
            let releaseName = root["name"] as? String ?? ""
            let releaseUrl = root["html_url"] as? String ?? "\(Self.repoUrl)/releases"

            // Look for a macOS arm64 .dmg asset in the release
            var downloadUrl: String?
            var fileName: String?
            var firstAssetName: String?

            if let assets = root["assets"] as? [[String: Any]] {
                for asset in assets {
                    let name = asset["name"] as? String ?? ""
                    let dl = asset["browser_download_url"] as? String ?? ""
                    if firstAssetName == nil, !name.isEmpty {
                        firstAssetName = name
                    }
                    if name.lowercased().hasSuffix(".dmg"), !dl.isEmpty {
                        fileName = name
                        downloadUrl = dl
                        let lower = name.lowercased()
                        if lower.contains("arm64") || lower.contains("macos") {
                            break
                        }
                    }
                }
            }

            guard let latestVersion =
                    SemanticVersion.extracting(from: rawTag)
                    ?? SemanticVersion.extracting(from: releaseName)
                    ?? SemanticVersion.extracting(from: fileName)
                    ?? SemanticVersion.extracting(from: firstAssetName)
            else {
                return UpdateCheckResult(
                    status: .error,
                    latestVersion: rawTag,
                    releaseUrl: releaseUrl,
                    installerDownloadUrl: nil,
                    installerFileName: nil,
                    message: "Unable to parse latest release version (\(rawTag))."
                )
            }

            if latestVersion <= Self.currentVersion {
                return UpdateCheckResult(
                    status: .upToDate,
                    latestVersion: latestVersion.description,
                    releaseUrl: releaseUrl,
                    installerDownloadUrl: nil,
                    installerFileName: nil,
                    message: "You're up to date (v\(Self.currentVersion))."
                )
            }

            return UpdateCheckResult(
                status: .updateAvailable,
                latestVersion: latestVersion.description,
                releaseUrl: releaseUrl,
                installerDownloadUrl: downloadUrl,
                installerFileName: fileName,
                message: "Version \(latestVersion) is available!"
            )
        } catch {
            return UpdateCheckResult(
                status: .error,
                latestVersion: nil,
                releaseUrl: nil,
                installerDownloadUrl: nil,
                installerFileName: nil,
                message: "Could not reach GitHub. Check your internet connection and try again."
            )
        }
    }

    public func downloadInstaller(
        from downloadUrl: String,
        fileName: String,
        onProgress: @escaping @Sendable (Int) -> Void
    ) async throws -> URL {
        guard let url = URL(string: downloadUrl) else {
            throw URLError(.badURL)
        }

        let safeName = URL(fileURLWithPath: fileName.isEmpty ? "FilterCheck-Update-macOS-arm64.dmg" : fileName).lastPathComponent
        let destURL = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)

        let delegate = InstallerDownloadDelegate(destinationURL: destURL, onProgress: onProgress)
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 300
        config.httpAdditionalHeaders = ["User-Agent": "FilterCheck/\(Self.currentVersion)"]

        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }

        return try await delegate.download(url: url, using: session)
    }
}

private final class InstallerDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destinationURL: URL
    private let onProgress: @Sendable (Int) -> Void
    private let lastPercent = OSAllocatedUnfairLock<Int>(initialState: -1)
    private let continuationLock = OSAllocatedUnfairLock<CheckedContinuation<URL, Error>?>(initialState: nil)

    init(destinationURL: URL, onProgress: @escaping @Sendable (Int) -> Void) {
        self.destinationURL = destinationURL
        self.onProgress = onProgress
    }

    func download(url: URL, using session: URLSession) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            continuationLock.withLock { $0 = continuation }
            session.downloadTask(with: url).resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let percent = Int(min(100, max(0, (totalBytesWritten * 100) / totalBytesExpectedToWrite)))
        let shouldReport = lastPercent.withLock { prev -> Bool in
            guard percent != prev else { return false }
            prev = percent
            return true
        }
        if shouldReport {
            onProgress(percent)
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        do {
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.moveItem(at: location, to: destinationURL)
            onProgress(100)
            let cont = continuationLock.withLock { state -> CheckedContinuation<URL, Error>? in
                let c = state
                state = nil
                return c
            }
            cont?.resume(returning: destinationURL)
        } catch {
            let cont = continuationLock.withLock { state -> CheckedContinuation<URL, Error>? in
                let c = state
                state = nil
                return c
            }
            cont?.resume(throwing: error)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        let cont = continuationLock.withLock { state -> CheckedContinuation<URL, Error>? in
            let c = state
            state = nil
            return c
        }
        cont?.resume(throwing: error)
    }
}
