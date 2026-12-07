import FilterCheckCore
import XCTest

final class FilterCheckTests: XCTestCase {
    func testDomainNormalization() {
        XCTAssertEqual(DomainValidator.normalize("https://Example.COM/path/to/page"), "example.com")
        XCTAssertEqual(DomainValidator.normalize("  http://google.com.  "), "google.com")
        XCTAssertEqual(DomainValidator.normalize("13.248.66.2"), "13.248.66.2")
    }

    func testDomainAndIPValidation() {
        XCTAssertTrue(DomainValidator.isValidDomainOrIP("example.com"))
        XCTAssertTrue(DomainValidator.isValidDomainOrIP("sub.domain-1.ir"))
        XCTAssertTrue(DomainValidator.isValidDomainOrIP("13.248.66.2"))
        XCTAssertTrue(DomainValidator.isValidDomainOrIP("2606:4700:4700::1111"))

        XCTAssertFalse(DomainValidator.isValidDomainOrIP(""))
        XCTAssertFalse(DomainValidator.isValidDomainOrIP("localhost"))
        XCTAssertFalse(DomainValidator.isValidDomainOrIP("bad host.com"))
        XCTAssertFalse(DomainValidator.isValidDomainOrIP("-invalid.com"))
    }

    func testSinkholeAndCountryFlagFormatting() {
        XCTAssertTrue(ConnectivityService.isSinkholeAddress("10.10.34.35"))
        XCTAssertTrue(ConnectivityService.isSinkholeAddress("10.10.34.36"))
        XCTAssertFalse(ConnectivityService.isSinkholeAddress("1.1.1.1"))

        XCTAssertEqual(ConnectivityService.countryCodeToFlag("IR"), "🇮🇷")
        XCTAssertEqual(ConnectivityService.countryCodeToFlag("us"), "🇺🇸")
        XCTAssertEqual(ConnectivityService.countryCodeToFlag("invalid"), "")
        XCTAssertEqual(
            ConnectivityService.formatLocation(city: "Tehran", country: "Iran", countryCode: "IR"),
            "🇮🇷  Tehran, Iran"
        )
    }

    @MainActor
    func testServerItemHistorySparklineAndLatencyQuality() {
        let item = ServerItem(host: "google.com", displayName: "google.com")
        XCTAssertEqual(item.status, .testing)
        XCTAssertEqual(item.latencyQuality, .none)
        XCTAssertFalse(item.sparkline.hasHistory)

        item.recordResult(isOnline: true, pingMs: 42)
        XCTAssertEqual(item.status, .online)
        XCTAssertEqual(item.latencyQuality, .fast)
        XCTAssertEqual(item.pingText, "42 ms")
        XCTAssertEqual(item.sparkline.linePoints.count, 2)

        item.recordResult(isOnline: true, pingMs: 140)
        XCTAssertEqual(item.latencyQuality, .moderate)

        item.recordResult(isOnline: true, pingMs: 260)
        XCTAssertEqual(item.latencyQuality, .slow)

        // Ensure history caps at 12 samples
        for ms in 1...15 {
            item.recordResult(isOnline: true, pingMs: 20 + ms * 5)
        }
        XCTAssertEqual(item.history.count, ServerItem.maxHistory)
        XCTAssertEqual(item.sparkline.linePoints.count, ServerItem.maxHistory)
        XCTAssertEqual(item.sparkline.fillPoints.count, ServerItem.maxHistory + 2)
    }

    func testSpeedGaugeMathAndJitter() {
        XCTAssertEqual(SpeedGaugeMath.gaugeFraction(forMbps: 0), 0.0, accuracy: 0.0001)
        XCTAssertEqual(SpeedGaugeMath.gaugeFraction(forMbps: 10), 0.22, accuracy: 0.0001)
        XCTAssertEqual(SpeedGaugeMath.gaugeFraction(forMbps: 50), 0.50, accuracy: 0.0001)
        XCTAssertEqual(SpeedGaugeMath.gaugeFraction(forMbps: 150), 0.75, accuracy: 0.0001)
        XCTAssertEqual(SpeedGaugeMath.gaugeFraction(forMbps: 500), 1.0, accuracy: 0.0001)
        XCTAssertEqual(SpeedGaugeMath.gaugeFraction(forMbps: 950), 1.0, accuracy: 0.0001)

        XCTAssertEqual(SpeedGaugeMath.computeJitter([20, 24, 22, 26]), 3.3333, accuracy: 0.01)
        XCTAssertEqual(SpeedGaugeMath.computeJitter([40]), 0.0, accuracy: 0.0001)
    }

    func testSemanticVersionComparison() {
        let v031 = SemanticVersion(parsing: "v0.3.1")
        let v040 = SemanticVersion(parsing: "v0.4.0-beta")
        XCTAssertNotNil(v031)
        XCTAssertNotNil(v040)
        XCTAssertTrue(v031! < v040!)

        XCTAssertNil(SemanticVersion.extracting(from: "Windows"))
        XCTAssertEqual(
            SemanticVersion.extracting(from: "FilterCheck Windows - 0.3.1"),
            SemanticVersion(major: 0, minor: 3, patch: 1)
        )
        XCTAssertEqual(
            SemanticVersion.extracting(from: "FilterCheck-0.3.4-macOS-arm64.dmg"),
            SemanticVersion(major: 0, minor: 3, patch: 4)
        )
    }

    @MainActor
    func testIranAccessContainsDigikalaCom() {
        let hosts = DefaultPresets.iranAccessServers().map(\.host)
        XCTAssertTrue(hosts.contains("digikala.com"))
        XCTAssertFalse(hosts.contains("digikala.ir"))
    }

    func testSettingsPersistenceRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("FilterCheckTest-\(UUID().uuidString)", isDirectory: true)
        let settingsFile = tempDir.appendingPathComponent("settings.json")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let original = AppSettings(
            theme: "Dark",
            showMenuBarIcon: false,
            customRealNet: [CustomServerEntry(tag: "Cloudflare", domain: "1.1.1.1")],
            customIranAccess: [CustomServerEntry(tag: "Shaparak", domain: "shaparak.ir")],
            customIranVods: [CustomServerEntry(tag: "MyVOD", domain: "vod.ir")]
        )
        SettingsService.save(original, to: settingsFile)
        let loaded = SettingsService.load(from: settingsFile)
        XCTAssertEqual(loaded, original)
    }
}
