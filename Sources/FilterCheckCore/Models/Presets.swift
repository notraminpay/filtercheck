import Darwin
import Foundation

public enum DefaultPresets {
    public static let maxCustomPerPage = 3

    @MainActor
    public static func realNetServers() -> [ServerItem] {
        [
            ServerItem(host: "google.com", displayName: "google.com"),
            ServerItem(host: "microsoft.com", displayName: "microsoft.com"),
            ServerItem(host: "youtube.com", displayName: "youtube.com"),
            ServerItem(host: "telegram.me", displayName: "telegram.me"),
            ServerItem(host: "instagram.com", displayName: "instagram.com"),
            ServerItem(host: "github.com", displayName: "github.com"),
            ServerItem(host: "x.ai", displayName: "x.ai"),
            ServerItem(host: "fa.wikipedia.org", displayName: "fa.wikipedia.org"),
            ServerItem(
                host: "codm.activision.com",
                pingTargetOverride: "13.248.66.2",
                displayName: "COD:M Login🎮",
                showHostSubtitle: true
            ),
            ServerItem(host: "pornhub.com", displayName: "pornhub.com")
        ]
    }

    @MainActor
    public static func iranAccessServers() -> [ServerItem] {
        [
            ServerItem(host: "isna.ir", displayName: "isna.ir"),
            ServerItem(host: "irna.ir", displayName: "irna.ir"),
            ServerItem(host: "iran.ir", displayName: "iran.ir"),
            ServerItem(host: "firouzeh.com", displayName: "firouzeh.com"),
            ServerItem(host: "aparat.com", displayName: "aparat.com"),
            ServerItem(host: "bpm.shaparak.ir", displayName: "bpm.shaparak.ir"),
            ServerItem(host: "divar.ir", displayName: "divar.ir"),
            ServerItem(host: "digikala.com", displayName: "digikala.com"),
            ServerItem(host: "hooshang.ai", displayName: "hooshang.ai")
        ]
    }

    @MainActor
    public static func iranVods() -> [VodItem] {
        [
            VodItem(name: "Filimo", websiteHost: "filimo.com", cdnHost: "dstream16.asset.filimo.com"),
            VodItem(name: "Namava", websiteHost: "namava.ir", cdnHost: nil),
            VodItem(name: "Filmnet", websiteHost: "filmnet.ir", cdnHost: "edge-hkmhalf-02.filmnet.ir"),
            VodItem(name: "Aparat", websiteHost: "aparat.com", cdnHost: "hajifirouz24.asset.aparat.com"),
            VodItem(name: "Sheyda", websiteHost: "sheyda.tv", cdnHost: "cdn-me4.sheyda.tv"),
            VodItem(name: "Afarinak", websiteHost: "afarinak.com", cdnHost: "vod.afarinak.com"),
            VodItem(name: "Telewebion", websiteHost: "telewebion.ir", cdnHost: "archive-khayyam1204.telewebion.ir")
        ]
    }

    @MainActor
    public static func customServer(tag: String, domain: String) -> ServerItem {
        ServerItem(host: domain, displayName: tag, showHostSubtitle: true, isCustom: true)
    }
}

public enum DomainValidator {
    public static func normalize(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        if lower.hasPrefix("https://") {
            text = String(text.dropFirst(8))
        } else if lower.hasPrefix("http://") {
            text = String(text.dropFirst(7))
        }

        if let slashIdx = text.firstIndex(of: "/") {
            text = String(text[..<slashIdx])
        }

        return text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
    }

    public static func isIPv4(_ host: String) -> Bool {
        var addr = in_addr()
        return host.withCString { inet_pton(AF_INET, $0, &addr) } == 1
    }

    public static func isIPv6(_ host: String) -> Bool {
        var addr = in6_addr()
        return host.withCString { inet_pton(AF_INET6, $0, &addr) } == 1
    }

    public static func isIPAddress(_ host: String) -> Bool {
        isIPv4(host) || isIPv6(host)
    }

    public static func isValidDomainOrIP(_ host: String) -> Bool {
        guard !host.isEmpty, host.count <= 253, !host.contains(" ") else {
            return false
        }
        if isIPAddress(host) {
            return true
        }
        guard host.contains(".") else { return false }

        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2 else { return false }

        for label in labels {
            guard !label.isEmpty, label.count <= 63 else { return false }
            guard !label.hasPrefix("-"), !label.hasSuffix("-") else { return false }
            for scalar in label.unicodeScalars {
                let valid = (scalar.value >= 48 && scalar.value <= 57)   // 0-9
                    || (scalar.value >= 65 && scalar.value <= 90)        // A-Z
                    || (scalar.value >= 97 && scalar.value <= 122)       // a-z
                    || scalar.value == 45                                // -
                if !valid { return false }
            }
        }
        return true
    }
}
