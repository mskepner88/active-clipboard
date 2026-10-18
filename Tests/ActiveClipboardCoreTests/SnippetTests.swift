import XCTest
@testable import ActiveClipboardCore

final class SnippetTests: XCTestCase {
    func testExtractsVariablesInOrderWithoutDuplicates() {
        let names = SnippetEngine.variables(in: "Hi {{ name }}, {{clipboard}} then {{name}} and {{date}}").map(\.name)
        XCTAssertEqual(names, ["name", "clipboard", "date"])
        let user = SnippetEngine.userVariables(in: "Hi {{name}} {{clipboard}}").map(\.name)
        XCTAssertEqual(user, ["name"])
    }

    func testBuiltinsAndOverrides() {
        let date = Fixtures.date("2026-10-16T15:04:00Z")
        let context = SnippetContext(
            clipboard: "copied line",
            selection: "",
            date: date,
            timeZone: TimeZone(secondsFromGMT: 0)!,
            values: ["name": "Ada", "date": "override"]
        )
        let output = SnippetEngine.render("{{name}} | {{clipboard}} | {{date}} | {{selection}} | {{missing}}", context: context)
        XCTAssertEqual(output, "Ada | copied line | override |  | {{missing}}")
    }

    func testDateBuiltinUsesProvidedTimeZone() {
        let date = Fixtures.date("2026-10-16T03:30:00Z")
        let zone = TimeZone(secondsFromGMT: -8 * 3600)!
        let context = SnippetContext(date: date, timeZone: zone)
        XCTAssertEqual(SnippetEngine.render("{{date}}", context: context), "2026-10-15")
    }

    func testDoesNotTreatSingleBracesOrEscapedLeadingBraceAsVariables() {
        XCTAssertTrue(SnippetEngine.variables(in: "not {name} and {{{name}}").isEmpty)
    }

    func testMarkdownRoundTrip() {
        let snippet = Snippet(
            id: UUID(uuidString: "550e8400-e29b-41d4-a716-446655440000")!,
            title: "Review: \"careful\"",
            body: "Look at {{code}}\n\nNotes stay.",
            tags: ["review", "code"],
            notes: "Use when: reviewing a diff",
            createdAt: Fixtures.date("2026-10-16T15:04:00Z"),
            updatedAt: Fixtures.date("2026-10-16T16:00:00Z"),
            filename: "review-550e8400.md"
        )
        let parsed = SnippetMarkdown.parse(SnippetMarkdown.serialize(snippet), filename: snippet.filename)
        XCTAssertEqual(parsed.id, snippet.id)
        XCTAssertEqual(parsed.title, snippet.title)
        XCTAssertEqual(parsed.body, snippet.body)
        XCTAssertEqual(parsed.tags, snippet.tags)
        XCTAssertEqual(parsed.notes, snippet.notes)
        XCTAssertEqual(parsed.createdAt, snippet.createdAt)
        XCTAssertEqual(parsed.updatedAt, snippet.updatedAt)
    }

    func testFileWithoutFrontMatterUsesFilenameAsTitle() {
        let parsed = SnippetMarkdown.parse("Hello {{team}}\n", filename: "standup.md")
        XCTAssertEqual(parsed.title, "standup")
        XCTAssertEqual(parsed.body, "Hello {{team}}")
    }

    func testPromoteClipAndRefuseSecret() throws {
        let now = Fixtures.date("2026-10-16T15:04:00Z")
        let plain = try storedClip(text: "Remember the milk", now: now)
        guard case .snippet(let snippet) = SnippetFactory.promote(plain, now: now) else {
            return XCTFail("Expected a snippet")
        }
        XCTAssertEqual(snippet.title, "Remember the milk")
        XCTAssertTrue(snippet.filename.hasSuffix(".md"))
        XCTAssertEqual(snippet.body, "Remember the milk")

        let secret = try storedClip(text: "AKIAIOSFODNN7EXAMPLE", now: now)
        XCTAssertEqual(SnippetFactory.promote(secret, now: now), .refusedSensitive)
    }

    private func storedClip(text: String, now: Date) throws -> Clip {
        let (store, root) = try Fixtures.makeStore()
        defer { try? FileManager.default.removeItem(at: root) }
        let result = try store.ingest(ClipDraft(plainText: text), settings: .default, now: now)
        guard case .stored(let clip) = result else {
            throw StoreError.message("not stored")
        }
        return clip
    }
}
