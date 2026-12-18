import XCTest
@testable import ActiveClipboardCore

final class TipNudgeTests: XCTestCase {
    private let launch = Fixtures.date("2026-01-01T00:00:00Z")

    func testHiddenBeforeEitherThreshold() {
        let almostTwoWeeks = launch.addingTimeInterval(TipNudge.dayLength * 14 - 1)
        XCTAssertFalse(eligible(pastes: 0, at: launch))
        XCTAssertFalse(eligible(pastes: 99, at: launch))
        XCTAssertFalse(eligible(pastes: 99, at: almostTwoWeeks))
        XCTAssertFalse(eligible(pastes: 0, at: almostTwoWeeks))
    }

    func testPasteThresholdShowsAt100EvenOnTheFirstDay() {
        XCTAssertTrue(eligible(pastes: 100, at: launch))
        XCTAssertTrue(eligible(pastes: 101, at: launch.addingTimeInterval(60)))
        XCTAssertTrue(eligible(pastes: 100, at: launch, firstLaunchAt: nil))
    }

    func testDayThresholdShowsAtFourteenDaysWithNoPastes() {
        let exact = launch.addingTimeInterval(TipNudge.dayLength * 14)
        let later = launch.addingTimeInterval(TipNudge.dayLength * 20)
        XCTAssertTrue(eligible(pastes: 0, at: exact))
        XCTAssertTrue(eligible(pastes: 3, at: later))
    }

    func testWhicheverThresholdComesFirst() {
        let oneDayLater = launch.addingTimeInterval(TipNudge.dayLength)
        XCTAssertTrue(eligible(pastes: 100, at: oneDayLater))
        XCTAssertFalse(eligible(pastes: 1, at: oneDayLater))
        XCTAssertTrue(eligible(pastes: 0, at: launch.addingTimeInterval(TipNudge.dayLength * 14)))
    }

    func testDismissedForeverHidesTheNudge() {
        let longAfter = launch.addingTimeInterval(TipNudge.dayLength * 40)
        XCTAssertFalse(eligible(pastes: 100, at: launch, dismissedForever: true))
        XCTAssertFalse(eligible(pastes: 0, at: longAfter, dismissedForever: true))
        XCTAssertFalse(eligible(pastes: 500, at: longAfter, dismissedForever: true))
        XCTAssertFalse(eligible(pastes: 100, at: longAfter, firstLaunchAt: nil, dismissedForever: true))
    }

    func testMissingFirstLaunchDoesNotStartTheDayClock() {
        XCTAssertFalse(eligible(pastes: 0, at: launch.addingTimeInterval(TipNudge.dayLength * 30), firstLaunchAt: nil))
        XCTAssertFalse(eligible(pastes: -1, at: launch))
    }

    func testDismissalAndCountersPersistAndLegacySettingsStillLoad() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("active-clipboard-\(UUID().uuidString)", isDirectory: true)
        let store = try AppStore(root: root)
        defer { try? FileManager.default.removeItem(at: root) }

        var settings = AppSettings.default
        settings.successfulPasteCount = 100
        settings.firstLaunchAt = launch
        settings.tipNudgeDismissedForever = true
        try store.saveSettings(settings)

        let saved = try String(contentsOf: store.settingsURL, encoding: .utf8)
        XCTAssertTrue(saved.contains("\"tipNudgeDismissedForever\""))
        XCTAssertFalse(saved.contains("coffeeNudgeDismissedForever"))

        let loaded = try AppStore(root: root).loadSettings()
        XCTAssertEqual(loaded.successfulPasteCount, 100)
        XCTAssertEqual(loaded.firstLaunchAt, launch)
        XCTAssertTrue(loaded.tipNudgeDismissedForever)
        XCTAssertFalse(
            TipNudge.isEligible(
                successfulPasteCount: loaded.successfulPasteCount,
                firstLaunchAt: loaded.firstLaunchAt,
                now: launch.addingTimeInterval(TipNudge.dayLength * 14),
                dismissedForever: loaded.tipNudgeDismissedForever
            )
        )

        let data = try Data(contentsOf: store.settingsURL)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "successfulPasteCount")
        object.removeValue(forKey: "firstLaunchAt")
        object.removeValue(forKey: "tipNudgeDismissedForever")
        let stripped = try JSONSerialization.data(withJSONObject: object)
        try stripped.write(to: store.settingsURL, options: .atomic)

        let legacy = try AppStore(root: root).loadSettings()
        XCTAssertEqual(legacy.successfulPasteCount, 0)
        XCTAssertNil(legacy.firstLaunchAt)
        XCTAssertFalse(legacy.tipNudgeDismissedForever)
        XCTAssertEqual(legacy.hotkey, .ctrlShiftSpace)
        XCTAssertEqual(legacy.retentionCount, AppSettings.default.retentionCount)
        XCTAssertFalse(
            TipNudge.isEligible(
                successfulPasteCount: legacy.successfulPasteCount,
                firstLaunchAt: legacy.firstLaunchAt,
                now: launch,
                dismissedForever: legacy.tipNudgeDismissedForever
            )
        )
    }

    func testOldCoffeeNudgeKeyStillCountsAsDismissed() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("active-clipboard-\(UUID().uuidString)", isDirectory: true)
        let store = try AppStore(root: root)
        defer { try? FileManager.default.removeItem(at: root) }

        var settings = AppSettings.default
        settings.successfulPasteCount = 100
        settings.firstLaunchAt = launch
        try store.saveSettings(settings)

        let data = try Data(contentsOf: store.settingsURL)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "tipNudgeDismissedForever")
        object["coffeeNudgeDismissedForever"] = true
        try JSONSerialization.data(withJSONObject: object).write(to: store.settingsURL, options: .atomic)

        let loaded = try AppStore(root: root).loadSettings()
        XCTAssertTrue(loaded.tipNudgeDismissedForever)
        XCTAssertFalse(
            TipNudge.isEligible(
                successfulPasteCount: loaded.successfulPasteCount,
                firstLaunchAt: loaded.firstLaunchAt,
                now: launch,
                dismissedForever: loaded.tipNudgeDismissedForever
            )
        )

        object["tipNudgeDismissedForever"] = false
        object["coffeeNudgeDismissedForever"] = true
        try JSONSerialization.data(withJSONObject: object).write(to: store.settingsURL, options: .atomic)
        let both = try AppStore(root: root).loadSettings()
        XCTAssertTrue(both.tipNudgeDismissedForever)
    }

    func testBundleIdentifierMatchesInfoPlist() throws {
        let plistURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("AppBundle/Info.plist")
        let data = try Data(contentsOf: plistURL)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any])
        XCTAssertEqual(plist["CFBundleIdentifier"] as? String, Brand.bundleIdentifier)
        XCTAssertTrue(Brand.bundleIdentifier.hasPrefix("com.skeptacularapps."))
        XCTAssertEqual(Brand.tipURL.absoluteString, "https://skeptacularapps.com/give-thanks")
        XCTAssertEqual(Brand.tipMenuTitle, "Leave a tip")
        XCTAssertFalse(TipNudge.message.contains("$"))
        XCTAssertFalse(TipNudge.message.localizedCaseInsensitiveContains("coffee"))
        XCTAssertFalse(TipNudge.tipButtonTitle.localizedCaseInsensitiveContains("coffee"))
        XCTAssertEqual(Brand.homebrewTap, "skeptacularapps/tap")
        XCTAssertEqual(Brand.displayName, "Skeptacular Apps")
    }

    private func eligible(pastes: Int, at now: Date, dismissedForever: Bool = false) -> Bool {
        eligible(pastes: pastes, at: now, firstLaunchAt: launch, dismissedForever: dismissedForever)
    }

    private func eligible(
        pastes: Int,
        at now: Date,
        firstLaunchAt: Date?,
        dismissedForever: Bool = false
    ) -> Bool {
        TipNudge.isEligible(
            successfulPasteCount: pastes,
            firstLaunchAt: firstLaunchAt,
            now: now,
            dismissedForever: dismissedForever
        )
    }
}
