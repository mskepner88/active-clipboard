import XCTest
@testable import ActiveClipboardCore

final class PackRendererTests: XCTestCase {
    func testPlainBundleRendersEachClip() {
        let first = clip(text: "Alpha body", source: "Safari", at: Fixtures.date("2026-10-16T15:04:00Z"))
        let second = clip(text: "Beta body", source: "Notes", at: Fixtures.date("2026-10-16T15:05:00Z"))
        let pack = PackBuilder.make(
            title: "Research",
            template: .plainBundle,
            clips: [first, second],
            now: Fixtures.date("2026-10-16T15:06:00Z")
        )
        let rendered = PackRenderer.render(pack, options: PackRenderOptions(timeZone: TimeZone(secondsFromGMT: 0)!))
        XCTAssertTrue(rendered.hasPrefix("# Research\n"))
        XCTAssertTrue(rendered.contains("## Alpha body"))
        XCTAssertTrue(rendered.contains("Beta body"))
        XCTAssertTrue(rendered.contains("Safari"))
        XCTAssertTrue(rendered.contains("2026-10-16 15:04"))
        XCTAssertTrue(rendered.contains("Notes"))
        XCTAssertFalse(rendered.contains("## Desired outcome"))
    }

    func testHandoffTemplateHasSevenSections() {
        let outcome = clip(text: "Ship the panel", source: "Notes", at: Fixtures.date("2026-10-16T15:04:00Z"))
        let source = clip(text: "Spec section 5", source: "Safari", at: Fixtures.date("2026-10-16T15:05:00Z"))
        let pack = PackBuilder.make(
            title: "Clipboard MVP",
            template: .handoffTaskRecord,
            clips: [outcome, source],
            sections: [outcome.id: .outcome, source.id: .sources],
            now: Fixtures.date("2026-10-16T15:06:00Z")
        )
        let rendered = PackRenderer.render(pack, options: PackRenderOptions(timeZone: TimeZone(secondsFromGMT: 0)!))
        for section in HandoffSection.allCases {
            XCTAssertTrue(rendered.contains("## \(section.heading)"), "missing \(section.heading)")
        }
        XCTAssertTrue(rendered.contains("Ship the panel"))
        XCTAssertTrue(rendered.contains("Spec section 5"))
        XCTAssertTrue(rendered.contains("_None provided._"))
        XCTAssertEqual(pack.template, .handoffTaskRecord)
        XCTAssertEqual(PackTemplate.handoffTaskRecord.title, "Handoff / Task Record")
        XCTAssertEqual(PackTemplate.plainBundle.title, "Plain bundle")
    }

    func testSensitiveClipIsOmittedFromPackBody() {
        let secret = clip(text: "AKIAIOSFODNN7EXAMPLE", source: "Terminal", at: Fixtures.date("2026-10-16T15:04:00Z"))
        XCTAssertTrue(secret.classification.isSensitive)
        let safe = clip(text: "public note", source: "Notes", at: Fixtures.date("2026-10-16T15:05:00Z"))
        let pack = PackBuilder.make(title: "Mixed", template: .plainBundle, clips: [secret, safe])
        let rendered = PackRenderer.render(pack)
        XCTAssertFalse(rendered.contains("AKIAIOSFODNN7EXAMPLE"))
        XCTAssertTrue(rendered.contains("[sensitive clip omitted]"))
        XCTAssertTrue(rendered.contains("public note"))
    }

    private func clip(text: String, source: String, at date: Date) -> Clip {
        let classification = Classifier.classify(ClipInput(plainText: text))
        return Clip(
            createdAt: date,
            updatedAt: date,
            sourceAppName: source,
            plainText: text,
            classification: classification,
            contentHash: ContentHash.clip(text: text, imageData: nil, filePaths: [])
        )
    }
}
