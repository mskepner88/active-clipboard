import XCTest
@testable import ActiveClipboardCore

final class StorageTests: XCTestCase {
    var root: URL!
    var store: AppStore!

    override func setUp() {
        super.setUp()
        root = FileManager.default.temporaryDirectory.appendingPathComponent("active-clipboard-\(UUID().uuidString)", isDirectory: true)
        store = try! AppStore(root: root)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        store = nil
        root = nil
        super.tearDown()
    }

    func testSaveFailureGivesActionableMessage() throws {
        let missing = root.appendingPathComponent("gone", isDirectory: true)
        XCTAssertThrowsError(try JSONFiles.write([Clip](), to: missing.appendingPathComponent("history.json"))) { error in
            guard case StoreError.message(let text) = error else {
                return XCTFail("expected StoreError.message, got \(error)")
            }
            XCTAssertTrue(text.contains("Could not save history.json"))
            XCTAssertTrue(text.contains("permission"))
            XCTAssertEqual((error as NSError).localizedDescription, text)
        }
    }

    func testHistorySurvivesReloadAndPinsSortFirst() throws {
        let older = Fixtures.date("2026-10-16T15:00:00Z")
        let newer = Fixtures.date("2026-10-16T15:05:00Z")
        let first = try store.ingest(ClipDraft(plainText: "alpha", sourceAppName: "Notes"), settings: .default, now: older)
        let second = try store.ingest(ClipDraft(plainText: "beta", sourceAppName: "Safari"), settings: .default, now: newer)
        guard case .stored(let alpha) = first, case .stored(let beta) = second else {
            return XCTFail("clips were not stored")
        }
        _ = try store.setPinned(id: alpha.id, pinned: true, now: newer.addingTimeInterval(10))
        let reloaded = try AppStore(root: root)
        let clips = reloaded.loadClips(now: newer.addingTimeInterval(20))
        XCTAssertEqual(clips.map(\.plainText), ["alpha", "beta"])
        XCTAssertTrue(clips[0].pinned)
        XCTAssertFalse(clips[1].pinned)
        XCTAssertEqual(clips[1].id, beta.id)
    }

    func testDedupeRefreshesInsteadOfInserting() throws {
        let firstDate = Fixtures.date("2026-10-16T15:00:00Z")
        let secondDate = Fixtures.date("2026-10-16T15:10:00Z")
        _ = try store.ingest(ClipDraft(plainText: "same text"), settings: .default, now: firstDate)
        let again = try store.ingest(ClipDraft(plainText: "same text\n"), settings: .default, now: secondDate)
        guard case .refreshed(let clip) = again else {
            return XCTFail("expected refresh")
        }
        XCTAssertEqual(clip.updatedAt, secondDate)
        XCTAssertEqual(store.loadClips(now: secondDate).count, 1)
    }

    func testConcealedAndDenylistedClipsAreNeverStored() throws {
        let now = Fixtures.date("2026-10-16T15:00:00Z")
        let concealed = try store.ingest(
            ClipDraft(plainText: "do-not-store-concealed", pasteboardTypes: [PasteboardMarkers.concealed]),
            settings: .default,
            now: now
        )
        XCTAssertEqual(concealed, .rejected(.concealed))
        let denied = try store.ingest(
            ClipDraft(plainText: "do-not-store-vault", sourceAppName: "Keychain Access", sourceBundleID: "com.apple.keychainaccess"),
            settings: .default,
            now: now
        )
        XCTAssertEqual(denied, .rejected(.deniedApp))
        let raw = (try? String(contentsOf: store.historyURL, encoding: .utf8)) ?? ""
        XCTAssertFalse(raw.contains("do-not-store-concealed"))
        XCTAssertFalse(raw.contains("do-not-store-vault"))
        XCTAssertTrue(store.loadClips(now: now).isEmpty)
    }

    func testSecretsAreStoredMaskedInPreviewAndExpire() throws {
        let created = Fixtures.date("2026-10-16T15:00:00Z")
        let result = try store.ingest(ClipDraft(plainText: "AKIAIOSFODNN7EXAMPLE"), settings: .default, now: created)
        guard case .stored(let clip) = result else { return XCTFail("not stored") }
        XCTAssertEqual(clip.expiresAt, created.addingTimeInterval(120))
        XCTAssertFalse(clip.maskedPreview().contains("AKIAIOSFODNN7EXAMPLE"))
        let whileLive = try String(contentsOf: store.historyURL, encoding: .utf8)
        XCTAssertTrue(whileLive.contains("AKIAIOSFODNN7EXAMPLE"))
        XCTAssertEqual(store.loadClips(now: created.addingTimeInterval(121)).count, 0)
        let afterExpiry = try String(contentsOf: store.historyURL, encoding: .utf8)
        XCTAssertFalse(afterExpiry.contains("AKIAIOSFODNN7EXAMPLE"))
    }

    func testRetentionKeepsPinsAndDropsOldUnpinned() throws {
        let now = Fixtures.date("2026-10-16T15:00:00Z")
        let clips = [
            sample("ancient pin", at: now.addingTimeInterval(-40 * 86_400), pinned: true),
            sample("old", at: now.addingTimeInterval(-3 * 86_400), pinned: false),
            sample("mid", at: now.addingTimeInterval(-2 * 86_400), pinned: false),
            sample("recent", at: now.addingTimeInterval(-60), pinned: false),
        ]
        let kept = Retention.pruned(clips, countLimit: 2, dayLimit: 30, now: now)
        let texts = Set(kept.map { $0.plainText ?? "" })
        XCTAssertTrue(texts.contains("ancient pin"))
        XCTAssertTrue(texts.contains("recent"))
        XCTAssertTrue(texts.contains("mid"))
        XCTAssertFalse(texts.contains("old"))
        XCTAssertEqual(kept.filter { !$0.pinned }.count, 2)
        XCTAssertEqual(kept.first?.plainText, "ancient pin")

        var settings = AppSettings.default
        settings.retentionCount = 1
        _ = try store.ingest(ClipDraft(plainText: "one"), settings: settings, now: now)
        _ = try store.ingest(ClipDraft(plainText: "two"), settings: settings, now: now.addingTimeInterval(5))
        let stored = try store.applyRetention(settings: settings, now: now.addingTimeInterval(10))
        XCTAssertEqual(stored.map(\.plainText), ["two"])
    }

    private func sample(_ text: String, at date: Date, pinned: Bool) -> Clip {
        Clip(
            createdAt: date,
            updatedAt: date,
            plainText: text,
            classification: Classifier.classify(ClipInput(plainText: text)),
            pinned: pinned,
            contentHash: text
        )
    }

    func testImageAndFileClipsPersist() throws {
        let now = Fixtures.date("2026-10-16T15:00:00Z")
        let png = Data([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a])
        let image = try store.ingest(ClipDraft(imageData: png, sourceAppName: "Preview"), settings: .default, now: now)
        guard case .stored(let imageClip) = image else { return XCTFail("image not stored") }
        XCTAssertEqual(imageClip.classification.primary, .image)
        let loaded = try XCTUnwrap(imageClip.imageRelativePath.flatMap { store.loadImage(relativePath: $0) })
        XCTAssertEqual(loaded, png)

        let file = try store.ingest(
            ClipDraft(filePaths: ["/tmp/notes.txt", "/tmp/photo.png"], sourceAppName: "Finder"),
            settings: .default,
            now: now.addingTimeInterval(1)
        )
        guard case .stored(let fileClip) = file else { return XCTFail("file not stored") }
        XCTAssertEqual(fileClip.classification.primary, .file)
        let reloaded = try AppStore(root: root).loadClips(now: now.addingTimeInterval(2))
        XCTAssertEqual(reloaded.count, 2)
    }

    func testSnippetFilesAndPacksRoundTrip() throws {
        let now = Fixtures.date("2026-10-16T15:04:00Z")
        let id = UUID(uuidString: "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee")!
        let snippet = Snippet(
            id: id,
            title: "Standup",
            body: "Yesterday {{yesterday}}\nClipboard {{clipboard}}",
            tags: ["daily"],
            notes: "Morning",
            createdAt: now,
            updatedAt: now,
            filename: SnippetFilenames.make(title: "Standup", id: id)
        )
        try store.saveSnippet(snippet)
        let loaded = store.loadSnippets(now: now)
        XCTAssertEqual(loaded.errors, [])
        XCTAssertEqual(loaded.snippets.count, 1)
        XCTAssertEqual(loaded.snippets[0].body, snippet.body)
        let file = try String(contentsOf: store.snippetsURL.appendingPathComponent(snippet.filename), encoding: .utf8)
        XCTAssertTrue(file.contains("title:"))
        XCTAssertTrue(file.contains("{{yesterday}}"))

        let pack = ContextPack(
            title: "Saved",
            template: .handoffTaskRecord,
            items: [PackItem(title: "One", body: "Body", sourceApp: "Notes", capturedAt: now, section: .outcome)],
            createdAt: now,
            updatedAt: now
        )
        try store.savePack(pack)
        let packs = try AppStore(root: root).loadPacks()
        XCTAssertEqual(packs.count, 1)
        XCTAssertEqual(packs[0].template, .handoffTaskRecord)
        XCTAssertEqual(packs[0].items[0].body, "Body")
        try store.deletePack(id: pack.id)
        XCTAssertTrue(store.loadPacks().isEmpty)
    }

    func testCorruptHistoryAndSettingsFallBackWithDiagnostics() throws {
        try "not json".data(using: .utf8)!.write(to: store.historyURL)
        XCTAssertTrue(store.loadClips().isEmpty)

        try "{ broken".data(using: .utf8)!.write(to: store.settingsURL)
        XCTAssertEqual(store.loadSettings(), .default)

        let bad = store.snippetsURL.appendingPathComponent("bad.md")
        try FileManager.default.createDirectory(at: store.snippetsURL, withIntermediateDirectories: true)
        try "".data(using: .utf8)!.write(to: bad)
        let loaded = store.loadSnippets()
        XCTAssertTrue(loaded.snippets.isEmpty)
        XCTAssertEqual(loaded.errors.count, 1)
        XCTAssertTrue(loaded.errors[0].contains("bad.md"))
        XCTAssertTrue(loaded.errors[0].contains("is empty"))
    }

    func testSearchFiltersByKindAndText() throws {
        let now = Fixtures.date("2026-10-16T15:00:00Z")
        _ = try store.ingest(ClipDraft(plainText: "https://example.com/docs"), settings: .default, now: now)
        _ = try store.ingest(ClipDraft(plainText: "hello notes"), settings: .default, now: now.addingTimeInterval(1))
        let clips = store.loadClips(now: now.addingTimeInterval(2))
        let urls = HistoryQuery.filter(clips, search: "example", kind: .url)
        XCTAssertEqual(urls.count, 1)
        XCTAssertEqual(HistoryQuery.filter(clips, search: "notes", kind: nil).count, 1)
        XCTAssertEqual(HistoryQuery.filter(clips, search: "", kind: .plainText).count, 1)
    }
}
