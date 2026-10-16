import XCTest
@testable import ActiveClipboardCore

enum Fixtures {
    static func date(_ iso: String) -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        guard let date = formatter.date(from: iso) else {
            preconditionFailure("Bad date \(iso)")
        }
        return date
    }

    static func makeStore() throws -> (AppStore, URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("active-clipboard-\(UUID().uuidString)", isDirectory: true)
        return (try AppStore(root: root), root)
    }
}

final class SupportTests: XCTestCase {
    func testSHA256KnownVectors() {
        XCTAssertEqual(
            ContentHash.sha256Hex(Data()),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
        XCTAssertEqual(
            ContentHash.sha256Hex("abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }

    func testDefaultHotkeyDoesNotCollideAndSpotlightDoes() {
        XCTAssertTrue(HotkeyConflictChecker.conflicts(for: .ctrlShiftSpace).isEmpty)
        let spotlight = HotkeyConfig(keyCode: CarbonKeyCode.space, carbonModifiers: CarbonModifiers.command, display: "⌘Space")
        XCTAssertTrue(HotkeyConflictChecker.conflicts(for: spotlight).contains { $0.reason == "Spotlight" })
        let inputSource = HotkeyConfig(keyCode: CarbonKeyCode.space, carbonModifiers: CarbonModifiers.control, display: "⌃Space")
        XCTAssertFalse(HotkeyConflictChecker.conflicts(for: inputSource).isEmpty)
        let pasteStyle = HotkeyConfig(
            keyCode: CarbonKeyCode.ansiV,
            carbonModifiers: CarbonModifiers.command | CarbonModifiers.shift,
            display: "⌘⇧V"
        )
        XCTAssertTrue(HotkeyConflictChecker.conflicts(for: pasteStyle).contains { $0.reason.contains("Paste and Match Style") })
    }

    func testModifierOrderDoesNotMatter() {
        let a = HotkeyConfig(
            keyCode: CarbonKeyCode.space,
            carbonModifiers: CarbonModifiers.control | CarbonModifiers.shift,
            display: "a"
        )
        let b = HotkeyConfig(
            keyCode: CarbonKeyCode.space,
            carbonModifiers: CarbonModifiers.shift | CarbonModifiers.control,
            display: "b"
        )
        XCTAssertEqual(HotkeyConflictChecker.conflicts(for: a), HotkeyConflictChecker.conflicts(for: b))
    }

    func testDefaultSettingsDoNotAllowNetwork() {
        XCTAssertFalse(NetworkGate.mayContactNetwork(.default))
        XCTAssertEqual(
            AIActionGuard.authorize(settings: .default, clipIsSensitive: false),
            .denied("AI is off. Network actions stay disabled until you turn AI on in Settings.")
        )
    }

    func testSensitiveClipsAreNeverAuthorizedForAI() {
        var settings = AppSettings.default
        settings.ai = AISettings(enabled: true, provider: .ollama, endpoint: "http://127.0.0.1:11434", model: "llama3")
        XCTAssertTrue(NetworkGate.mayContactNetwork(settings))
        XCTAssertEqual(
            AIActionGuard.authorize(settings: settings, clipIsSensitive: true),
            .denied("Sensitive clips are never sent to an AI provider.")
        )
        settings.ai.endpoint = "   "
        XCTAssertFalse(NetworkGate.mayContactNetwork(settings))
    }

    func testSupportPathUsesApplicationSupportOnApplePlatforms() {
        let home = URL(fileURLWithPath: "/Users/matt", isDirectory: true)
        let root = SupportPaths.defaultRoot(home: home)
        #if os(macOS)
        XCTAssertTrue(root.path.contains("Library/Application Support/ActiveClipboard"))
        #else
        XCTAssertTrue(root.path.contains(".local/share/ActiveClipboard"))
        #endif
    }
}
