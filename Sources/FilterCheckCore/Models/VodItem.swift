import Foundation
import Observation

@Observable
@MainActor
public final class VodItem: Identifiable {
    public let id = UUID()
    public let name: String
    public let website: ServerItem
    public let cdn: ServerItem?
    public let isCustom: Bool

    public init(
        name: String,
        websiteHost: String,
        cdnHost: String? = nil,
        isCustom: Bool = false
    ) {
        self.name = name
        self.website = ServerItem(host: websiteHost, displayName: "Website")
        if let cdnHost, !cdnHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.cdn = ServerItem(host: cdnHost, displayName: "CDN")
        } else {
            self.cdn = nil
        }
        self.isCustom = isCustom
    }

    public var isNotTesting: Bool {
        website.isNotTesting && (cdn?.isNotTesting ?? true)
    }

    public var allEndpoints: [ServerItem] {
        if let cdn {
            return [website, cdn]
        }
        return [website]
    }
}
