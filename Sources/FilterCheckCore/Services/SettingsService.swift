import Foundation

public struct CustomServerEntry: Codable, Equatable, Sendable {
    public var tag: String
    public var domain: String

    public init(tag: String, domain: String) {
        self.tag = tag
        self.domain = domain
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    /// `"System"`, `"Light"`, or `"Dark"`
    public var theme: String
    public var showMenuBarIcon: Bool
    public var customRealNet: [CustomServerEntry]
    public var customIranAccess: [CustomServerEntry]
    public var customIranVods: [CustomServerEntry]

    public init(
        theme: String = "System",
        showMenuBarIcon: Bool = true,
        customRealNet: [CustomServerEntry] = [],
        customIranAccess: [CustomServerEntry] = [],
        customIranVods: [CustomServerEntry] = []
    ) {
        self.theme = theme
        self.showMenuBarIcon = showMenuBarIcon
        self.customRealNet = customRealNet
        self.customIranAccess = customIranAccess
        self.customIranVods = customIranVods
    }

    enum CodingKeys: String, CodingKey {
        case theme = "Theme"
        case showMenuBarIcon = "ShowMenuBarIcon"
        case customRealNet = "CustomRealNet"
        case customIranAccess = "CustomIranAccess"
        case customIranVods = "CustomIranVods"
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.theme = try container.decodeIfPresent(String.self, forKey: .theme) ?? "System"
        self.showMenuBarIcon = try container.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? true
        self.customRealNet = try container.decodeIfPresent([CustomServerEntry].self, forKey: .customRealNet) ?? []
        self.customIranAccess = try container.decodeIfPresent([CustomServerEntry].self, forKey: .customIranAccess) ?? []
        self.customIranVods = try container.decodeIfPresent([CustomServerEntry].self, forKey: .customIranVods) ?? []
    }
}

public enum SettingsService {
    public static var defaultSettingsURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("FilterCheck", isDirectory: true)
            .appendingPathComponent("settings.json")
    }

    public static func load(from url: URL = defaultSettingsURL) -> AppSettings {
        do {
            guard FileManager.default.fileExists(atPath: url.path) else {
                return AppSettings()
            }
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(AppSettings.self, from: data)
        } catch {
            return AppSettings()
        }
    }

    public static func save(_ settings: AppSettings, to url: URL = defaultSettingsURL) {
        do {
            let directory = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(settings)
            try data.write(to: url, options: .atomic)
        } catch {
            // Ignore disk write failures cleanly
        }
    }
}
