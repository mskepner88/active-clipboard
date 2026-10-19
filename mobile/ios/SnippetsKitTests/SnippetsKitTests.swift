import XCTest
import ActiveClipboardCore
import ActiveClipboardSnippetsKit

final class SnippetsKitTests: XCTestCase {
    func testKeyboardDoesNotRequestFullAccessOrNetwork() {
        XCTAssertFalse(KeyboardPolicy.requestsOpenAccess)
        XCTAssertFalse(KeyboardPolicy.usesNetwork)
        XCTAssertEqual(KeyboardPolicy.bundleIdentifier, "com.skeptacularapps.ActiveClipboard.Snippets")
        XCTAssertEqual(KeyboardPolicy.appGroupID, "group.com.skeptacularapps.ActiveClipboard.Snippets")
        XCTAssertEqual(Brand.tipURL.absoluteString, "https://skeptacularapps.com/tip")
        XCTAssertEqual(Brand.tipMenuTitle, "Leave a tip")
        XCTAssertEqual(TipJarNudge.tipButtonTitle, "Leave a tip")
        XCTAssertFalse(TipJarNudge.message.localizedCaseInsensitiveContains("coffee"))
        XCTAssertEqual(Brand.alsoFromURL.absoluteString, "https://github.com/mskepner88/token-usage-monitor")
    }

    func testFlaggedAndDetectedSecretsAreMaskedWithoutLosingTheBody() {
        let secretBody = "AKIAIOSFODNN7EXAMPLE"
        XCTAssertEqual(SnippetPreview.subtitle(body: secretBody, flaggedSecret: false), SnippetPreview.mask)
        XCTAssertEqual(SnippetPreview.subtitle(body: "hunter2", flaggedSecret: true), SnippetPreview.mask)
        XCTAssertEqual(SnippetPreview.subtitle(body: "Ship the panel", flaggedSecret: false), "Ship the panel")

        let now = date("2026-10-16T15:04:00Z")
        let draft = SnippetDrafting.make(title: "Key", body: secretBody, userFlag: false, now: now)
        XCTAssertTrue(draft.flaggedSecret)
        XCTAssertEqual(draft.snippet.body, secretBody)
        let search = SnippetPreview.searchText(snippet: draft.snippet, flaggedSecret: true)
        XCTAssertFalse(search.contains(secretBody))
        XCTAssertTrue(search.contains("Key"))
    }

    func testOrdinaryWordsAreNotMasked() {
        XCTAssertFalse(SnippetPreview.showsMask(body: "my password is correct", flaggedSecret: false))
        XCTAssertFalse(SnippetPreview.showsMask(body: "api_key=abcd", flaggedSecret: false))
    }

    func testPasteOfferUsesTheFirstLineAndFlagsTokens() {
        let now = date("2026-10-16T15:04:00Z")
        XCTAssertNil(SnippetDrafting.fromPaste("   \n", now: now))
        let draft = SnippetDrafting.fromPaste("Ship the panel\nDetails here", now: now)
        XCTAssertEqual(draft?.snippet.title, "Ship the panel")
        XCTAssertEqual(draft?.snippet.body, "Ship the panel\nDetails here")
        XCTAssertEqual(draft?.flaggedSecret, false)
        let leaked = SnippetDrafting.fromPaste("token AKIAIOSFODNN7EXAMPLE", now: now)
        XCTAssertEqual(leaked?.flaggedSecret, true)
        XCTAssertTrue(leaked?.snippet.body.contains("AKIAIOSFODNN7EXAMPLE") == true)
    }

    func testInsertRendersVariablesWithoutReadingTheClipboard() {
        let now = date("2026-10-16T15:04:00Z")
        let snippet = LibrarySeed.sample(now: now)
        XCTAssertEqual(KeyboardInsertion.userVariableNames(snippet), ["requester", "outcome"])
        let context = KeyboardInsertion.context(
            values: ["requester": "Ada", "outcome": "Ship it"],
            now: now,
            timeZone: TimeZone(secondsFromGMT: 0)!
        )
        XCTAssertEqual(context.clipboard, "")
        XCTAssertEqual(context.selection, "")
        let text = KeyboardInsertion.snippetText(snippet, context: context)
        XCTAssertTrue(text.contains("Requester: Ada"))
        XCTAssertTrue(text.contains("Desired outcome: Ship it"))
        XCTAssertTrue(text.contains("Date: 2026-10-16"))
        XCTAssertFalse(text.contains("{{requester}}"))
        XCTAssertTrue(text.contains("{{clipboard}}") == false)
    }

    func testPackInsertMatchesTheMacRenderer() {
        let pack = ContextPack(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            title: "Research",
            template: .plainBundle,
            items: [
                PackItem(
                    id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
                    title: "Alpha",
                    body: "Alpha body",
                    sourceApp: "Safari",
                    capturedAt: date("2026-10-16T15:04:00Z")
                )
            ],
            notes: "",
            createdAt: date("2026-10-16T15:06:00Z"),
            updatedAt: date("2026-10-16T15:06:00Z")
        )
        let zone = TimeZone(secondsFromGMT: 0)!
        let inserted = KeyboardInsertion.packText(pack, timeZone: zone)
        XCTAssertEqual(inserted, PackRenderer.render(pack, options: PackRenderOptions(timeZone: zone)))
        XCTAssertTrue(inserted.contains("# Research"))
        XCTAssertTrue(inserted.contains("Alpha body"))
        XCTAssertTrue(inserted.contains("2026-10-16 15:04"))
        XCTAssertFalse(SnippetPreview.packShowsMask(pack))

        var secretPack = pack
        secretPack.items[0].body = "AKIAIOSFODNN7EXAMPLE"
        XCTAssertTrue(SnippetPreview.packShowsMask(secretPack))
        XCTAssertEqual(SnippetPreview.packSubtitle(secretPack), SnippetPreview.mask)
        XCTAssertTrue(KeyboardInsertion.needsSecretConfirm(body: secretPack.items[0].body, flaggedSecret: false))
    }

    func testExchangeFixtureRoundTripAndMarkdownFiles() throws {
        let data = try Data(contentsOf: fixtureURL())
        let document = try LibraryCoding.decoder().decode(SnippetExchangeDocument.self, from: data)
        XCTAssertEqual(document.format, KeyboardPolicy.exchangeFormat)
        XCTAssertEqual(document.snippets.count, 1)
        XCTAssertEqual(document.secretIDs.count, 1)
        XCTAssertEqual(document.packs.first?.template, .plainBundle)
        var library = StoredLibrary()
        library = try SnippetExchange.merging(data, into: library)
        XCTAssertTrue(library.isFlaggedSecret(document.snippets[0].id))
        XCTAssertEqual(SnippetPreview.subtitle(body: library.snippets[0].body, flaggedSecret: true), SnippetPreview.mask)
        let exported = try SnippetExchange.exportData(library)
        let again = try LibraryCoding.decoder().decode(SnippetExchangeDocument.self, from: exported)
        XCTAssertEqual(again.snippets[0].id, document.snippets[0].id)
        let markdown = again.markdownFiles[document.snippets[0].filename]
        XCTAssertEqual(markdown, SnippetMarkdown.serialize(document.snippets[0]))
        let parsed = SnippetMarkdown.parse(markdown ?? "", filename: document.snippets[0].filename)
        XCTAssertEqual(parsed, document.snippets[0])
    }

    func testImportMergesAndForcesDetectedSecrets() throws {
        let now = date("2026-10-16T15:04:00Z")
        var library = StoredLibrary()
        library.successfulInsertCount = 4
        library.tipNudgeDismissedForever = true
        let kept = SnippetDrafting.make(title: "Keep me", body: "local", now: now)
        LibraryEditing.upsert(draft: kept, in: &library)

        let importedID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
        let imported = Snippet(
            id: importedID,
            title: "From Mac",
            body: "hello from the mac",
            tags: [],
            notes: "",
            createdAt: now,
            updatedAt: now,
            filename: "from-mac.md"
        )
        let array = try LibraryCoding.encoder().encode([imported])
        library = try SnippetExchange.merging(array, into: library)
        XCTAssertEqual(library.snippets.count, 2)
        XCTAssertEqual(library.successfulInsertCount, 4)
        XCTAssertTrue(library.tipNudgeDismissedForever)

        let leaked = Snippet(
            id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!,
            title: "Token",
            body: "AKIAIOSFODNN7EXAMPLE",
            tags: [],
            notes: "",
            createdAt: now,
            updatedAt: now,
            filename: "token.md"
        )
        library = try SnippetExchange.merging(try LibraryCoding.encoder().encode(leaked), into: library)
        XCTAssertTrue(library.isFlaggedSecret(leaked.id))

        let markdown = SnippetMarkdown.serialize(imported)
        library = SnippetExchange.mergingMarkdown(markdown, filename: imported.filename, into: library)
        XCTAssertEqual(library.snippets.filter { $0.id == importedID }.count, 1)

        XCTAssertThrowsError(try SnippetExchange.merging(Data("{\"format\":\"other\",\"version\":1}".utf8), into: library)) { error in
            XCTAssertEqual(error as? SnippetExchangeError, .unrecognized)
        }
        XCTAssertThrowsError(try SnippetExchange.merging(Data("{\"format\":\"active-clipboard-snippets\",\"version\":9,\"snippets\":[],\"secretIDs\":[],\"packs\":[],\"markdownFiles\":{}}".utf8), into: library))
    }

    func testNudgeUsesTheMacRulesAndSeedsOnce() {
        var library = StoredLibrary()
        let start = date("2026-10-16T15:04:00Z")
        library.noteAppLaunch(now: start)
        XCTAssertEqual(library.snippets.count, 1)
        XCTAssertEqual(library.snippets[0].title, "Task handoff")
        XCTAssertFalse(library.nudgeIsEligible(now: start))
        library.snippets = []
        library.noteAppLaunch(now: start.addingTimeInterval(10))
        XCTAssertTrue(library.snippets.isEmpty)
        XCTAssertEqual(library.firstLaunchAt, start)

        library.successfulInsertCount = TipJarNudge.pasteThreshold
        XCTAssertTrue(library.nudgeIsEligible(now: start))
        library.successfulInsertCount = 0
        library.tipNudgeDismissedForever = false
        let later = start.addingTimeInterval(TimeInterval(TipJarNudge.dayThreshold) * TipJarNudge.dayLength)
        XCTAssertTrue(library.nudgeIsEligible(now: later))
        library.tipNudgeDismissedForever = true
        XCTAssertFalse(library.nudgeIsEligible(now: later))
    }

    func testOldDismissedKeyStillHidesTheNudge() throws {
        let legacy = Data("{\"coffeeNudgeDismissedForever\":true,\"successfulInsertCount\":2}".utf8)
        let library = try LibraryCoding.decoder().decode(StoredLibrary.self, from: legacy)
        XCTAssertTrue(library.tipNudgeDismissedForever)
        XCTAssertEqual(library.successfulInsertCount, 2)
        XCTAssertFalse(library.nudgeIsEligible(now: Date()))
        let encoded = try XCTUnwrap(JSONSerialization.jsonObject(with: LibraryCoding.encoder().encode(library)) as? [String: Any])
        XCTAssertEqual(encoded["tipNudgeDismissedForever"] as? Bool, true)
        XCTAssertNil(encoded["coffeeNudgeDismissedForever"])
    }

    func testStoreRoundTripKeepsSecretsMaskedInPreview() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = LibraryStore.fileURL(in: directory)
        var library = StoredLibrary()
        library.noteAppLaunch(now: date("2026-10-16T15:04:00Z"))
        let draft = SnippetDrafting.make(
            title: "Door",
            body: "hunter2",
            userFlag: true,
            now: date("2026-10-16T16:00:00Z")
        )
        LibraryEditing.upsert(draft: draft, in: &library)
        library.recordInsert()
        try LibraryStore.save(library, to: url)
        let loaded = LibraryStore.load(from: url)
        XCTAssertEqual(loaded.successfulInsertCount, 1)
        XCTAssertTrue(loaded.isFlaggedSecret(draft.snippet.id))
        XCTAssertEqual(loaded.snippets.first { $0.id == draft.snippet.id }?.body, "hunter2")
        XCTAssertEqual(
            SnippetPreview.subtitle(body: "hunter2", flaggedSecret: loaded.isFlaggedSecret(draft.snippet.id)),
            SnippetPreview.mask
        )
        try? FileManager.default.removeItem(at: directory)
    }

    func testSearchSkipsSecretBodiesButFindsTitles() {
        let now = date("2026-10-16T15:04:00Z")
        var library = StoredLibrary()
        let hidden = SnippetDrafting.make(title: "Door code", body: "hunter2", userFlag: true, now: now)
        let visible = SnippetDrafting.make(title: "Greeting", body: "hello hunter", userFlag: false, now: now.addingTimeInterval(-10))
        LibraryEditing.upsert(draft: hidden, in: &library)
        LibraryEditing.upsert(draft: visible, in: &library)
        let found = LibraryEditing.matchingSnippets(library, query: "hunter")
        XCTAssertEqual(found.map(\.title), ["Greeting"])
        let byTitle = LibraryEditing.matchingSnippets(library, query: "door")
        XCTAssertEqual(byTitle.map(\.title), ["Door code"])
    }

    private func fixtureURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("fixtures/exchange.json")
    }

    private func date(_ string: String) -> Date {
        ISO8601DateFormatter().date(from: string)!
    }
}
