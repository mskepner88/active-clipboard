import XCTest
@testable import ActiveClipboardCore

/// The same `fixtures/contract.json` file is executed by the Rust companion.
/// If a case fails here, the fixture or the companion is out of date with this core.
final class FixtureContractTests: XCTestCase {
    private lazy var document: [String: Any] = {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("fixtures/contract.json")
        let data = try! Data(contentsOf: url)
        return try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    }()

    func testSharedContract() throws {
        checkBrand()
        checkClassify()
        checkPrivacy()
        checkVerdicts()
        checkTransforms()
        checkOffered()
        try checkSnippets()
        checkPacks()
        checkNudge()
        checkHotkeys()
        checkAI()
        checkHash()
        checkHistory()
        checkRetention()
        try checkStore()
    }

    private func checkBrand() {
        let brand = object("brand")
        XCTAssertEqual(Brand.displayName, brand["displayName"] as? String)
        XCTAssertEqual(Brand.tipURL.absoluteString, brand["tipURL"] as? String)
        XCTAssertEqual(Brand.alsoFromURL.absoluteString, brand["alsoFromURL"] as? String)
        XCTAssertEqual(Brand.tipMenuTitle, brand["tipMenuTitle"] as? String)
        XCTAssertEqual(Brand.alsoFromMenuTitle, brand["alsoFromMenuTitle"] as? String)
        XCTAssertEqual(Brand.bundleIdentifier, brand["bundleIdentifier"] as? String)
        XCTAssertEqual(Brand.homebrewTap, brand["homebrewTap"] as? String)
        XCTAssertEqual(TipJarNudge.message, brand["nudgeMessage"] as? String)
        XCTAssertEqual(TipJarNudge.buyButtonTitle, brand["nudgeBuy"] as? String)
        XCTAssertEqual(TipJarNudge.dismissButtonTitle, brand["nudgeDismiss"] as? String)
        XCTAssertEqual(TipJarNudge.pasteThreshold, brand["pasteThreshold"] as? Int)
        XCTAssertEqual(TipJarNudge.dayThreshold, brand["dayThreshold"] as? Int)
    }

    private func checkClassify() {
        for item in array("classify") {
            let name = item["name"] as! String
            let input = ClipInput(
                plainText: item["plainText"] as? String,
                hasImage: item["hasImage"] as? Bool ?? false,
                filePaths: item["filePaths"] as? [String] ?? []
            )
            let result = Classifier.classify(input)
            XCTAssertEqual(result.primary.rawValue, item["primary"] as? String, name)
            XCTAssertEqual(result.tags.map(\.rawValue), item["tags"] as? [String] ?? [], name)
            XCTAssertEqual(result.language, item["language"] as? String, name)
            XCTAssertEqual(result.colorHex, item["colorHex"] as? String, name)
            XCTAssertEqual(result.isSensitive, item["isSensitive"] as? Bool, name)
            XCTAssertEqual(result.secretKind, item["secretKind"] as? String, name)
        }
    }

    private func checkPrivacy() {
        for item in array("privacy") {
            let name = item["name"] as! String
            let text = item["text"] as! String
            XCTAssertEqual(PrivacyFilter.detectSecrets(in: text).map(\.kind), item["kinds"] as? [String] ?? [], name)
            if let masked = item["masked"] as? String {
                XCTAssertEqual(PrivacyFilter.mask(text), masked, name)
            }
        }
    }

    private func checkVerdicts() {
        for item in array("verdicts") {
            let name = item["name"] as! String
            let draft = ClipDraft(
                plainText: item["plainText"] as? String,
                filePaths: [],
                pasteboardTypes: item["pasteboardTypes"] as? [String] ?? [],
                sourceAppName: item["sourceAppName"] as? String,
                sourceBundleID: item["sourceBundleID"] as? String
            )
            switch PrivacyFilter.verdict(for: draft, policy: .default) {
            case .reject(let reason):
                XCTAssertEqual(item["result"] as? String, "rejected", name)
                XCTAssertEqual(reason.rawValue, item["reason"] as? String, name)
            case .allow(let sensitive, _):
                XCTAssertEqual(item["result"] as? String, "allowed", name)
                XCTAssertEqual(sensitive, item["sensitive"] as? Bool, name)
            }
        }
    }

    private func checkTransforms() {
        for item in array("transforms") {
            let name = item["name"] as! String
            let id = TransformID(rawValue: item["id"] as! String)!
            let output = Transforms.apply(id, to: TransformContext(
                plainText: item["plainText"] as! String,
                html: item["html"] as? String,
                language: item["language"] as? String
            ))
            XCTAssertEqual(output, item["expected"] as? String, name)
        }
    }

    private func checkOffered() {
        for item in array("offered") {
            let name = item["name"] as! String
            let classification = Classification(
                primary: ClipKind(rawValue: item["primary"] as! String)!,
                tags: (item["tags"] as! [String]).map { ClipKind(rawValue: $0)! }
            )
            let ids = Transforms.offered(for: classification, text: item["text"] as! String).map(\.rawValue)
            XCTAssertEqual(ids, item["ids"] as? [String], name)
        }
    }

    private func checkSnippets() throws {
        for item in array("snippets") {
            let name = item["name"] as! String
            let template = item["template"] as! String
            if let names = item["names"] as? [String] {
                XCTAssertEqual(SnippetEngine.variables(in: template).map(\.name), names, name)
            }
            if let names = item["userNames"] as? [String] {
                XCTAssertEqual(SnippetEngine.userVariables(in: template).map(\.name), names, name)
            }
            if let expected = item["expected"] as? String {
                let values = item["values"] as? [String: String] ?? [:]
                let context = SnippetContext(
                    clipboard: item["clipboard"] as? String ?? "",
                    selection: item["selection"] as? String ?? "",
                    date: (item["date"] as? String).map(Fixtures.date) ?? Date(),
                    timeZone: TimeZone(secondsFromGMT: item["timeZoneOffsetSeconds"] as? Int ?? 0)!,
                    values: values
                )
                XCTAssertEqual(SnippetEngine.render(template, context: context), expected, name)
            }
        }

        let file = object("snippetFile")
        let snippet = Snippet(
            id: UUID(uuidString: file["id"] as! String)!,
            title: file["title"] as! String,
            body: file["body"] as! String,
            tags: file["tags"] as! [String],
            notes: file["notes"] as! String,
            createdAt: Fixtures.date(file["created"] as! String),
            updatedAt: Fixtures.date(file["updated"] as! String),
            filename: file["filename"] as! String
        )
        XCTAssertEqual(SnippetMarkdown.serialize(snippet), file["serialized"] as? String)
        let parsed = SnippetMarkdown.parse(SnippetMarkdown.serialize(snippet), filename: snippet.filename)
        XCTAssertEqual(parsed.id, snippet.id)
        XCTAssertEqual(parsed.title, snippet.title)
        XCTAssertEqual(parsed.body, snippet.body)
        XCTAssertEqual(parsed.tags, snippet.tags)
        XCTAssertEqual(parsed.notes, snippet.notes)
        XCTAssertEqual(parsed.createdAt, snippet.createdAt)
        XCTAssertEqual(parsed.updatedAt, snippet.updatedAt)

        let loose = object("snippetLoose")
        let looseParsed = SnippetMarkdown.parse(loose["text"] as! String, filename: loose["filename"] as! String)
        XCTAssertEqual(looseParsed.title, loose["title"] as? String)
        XCTAssertEqual(looseParsed.body, loose["body"] as? String)

        let filename = object("filename")
        XCTAssertEqual(
            SnippetFilenames.make(title: filename["title"] as! String, id: UUID(uuidString: filename["id"] as! String)!),
            filename["expected"] as? String
        )

        let promoteCase = object("promote")
        let now = Fixtures.date("2026-10-16T15:04:00Z")
        let clip = textClip(id: "00000000-0000-0000-0000-0000000000d1", text: promoteCase["text"] as! String, source: nil, at: now)
        guard case .snippet(let promoted) = SnippetFactory.promote(clip, now: now) else {
            return XCTFail("expected a snippet")
        }
        XCTAssertEqual(promoted.title, promoteCase["title"] as? String)
        XCTAssertEqual(promoted.body, promoteCase["body"] as? String)
        XCTAssertEqual(promoted.tags, promoteCase["tags"] as? [String])
        XCTAssertEqual(promoted.notes, promoteCase["notes"] as? String)
        XCTAssertTrue(promoted.filename.hasPrefix(promoteCase["filenamePrefix"] as! String))
        XCTAssertTrue(promoted.filename.hasSuffix(promoteCase["filenameSuffix"] as! String))

        let secret = textClip(id: "00000000-0000-0000-0000-0000000000d2", text: object("promoteSecret")["text"] as! String, source: nil, at: now)
        XCTAssertEqual(SnippetFactory.promote(secret, now: now), .refusedSensitive)
    }

    private func checkPacks() {
        let titles = object("templateTitles")
        XCTAssertEqual(PackTemplate.plainBundle.title, titles["plainBundle"] as? String)
        XCTAssertEqual(PackTemplate.handoffTaskRecord.title, titles["handoffTaskRecord"] as? String)
        for item in array("packs") {
            let name = item["name"] as! String
            var clips: [Clip] = []
            var sections: [UUID: HandoffSection] = [:]
            for clipValue in item["clips"] as! [[String: Any]] {
                let clip = textClip(
                    id: clipValue["id"] as! String,
                    text: clipValue["text"] as! String,
                    source: clipValue["source"] as? String,
                    at: Fixtures.date(clipValue["at"] as! String)
                )
                if let section = clipValue["section"] as? String {
                    sections[clip.id] = HandoffSection(rawValue: section)
                }
                clips.append(clip)
            }
            let pack = PackBuilder.make(
                title: item["title"] as! String,
                template: PackTemplate(rawValue: item["template"] as! String)!,
                clips: clips,
                sections: sections,
                now: Fixtures.date("2026-10-16T15:06:00Z")
            )
            let rendered = PackRenderer.render(
                pack,
                options: PackRenderOptions(timeZone: TimeZone(secondsFromGMT: item["timeZoneOffsetSeconds"] as? Int ?? 0)!)
            )
            XCTAssertEqual(rendered, item["expected"] as? String, name)
            for needle in item["absent"] as? [String] ?? [] {
                XCTAssertFalse(rendered.contains(needle), name)
            }
        }
    }

    private func checkNudge() {
        for item in array("nudge") {
            let name = item["name"] as! String
            let eligible = TipJarNudge.isEligible(
                successfulPasteCount: item["pastes"] as! Int,
                firstLaunchAt: (item["firstLaunchAt"] as? String).map(Fixtures.date),
                now: Fixtures.date(item["now"] as! String),
                dismissedForever: item["dismissedForever"] as! Bool
            )
            XCTAssertEqual(eligible, item["eligible"] as? Bool, name)
        }
    }

    private func checkHotkeys() {
        for item in array("hotkeys") {
            let name = item["name"] as! String
            let config = HotkeyConfig(
                keyCode: UInt32(item["keyCode"] as! Int),
                carbonModifiers: UInt32(item["carbonModifiers"] as! Int),
                display: ""
            )
            XCTAssertEqual(HotkeyConflictChecker.conflicts(for: config).map(\.reason), item["reasons"] as? [String] ?? [], name)
        }
    }

    private func checkAI() {
        for item in array("ai") {
            let name = item["name"] as! String
            var settings = AppSettings.default
            settings.ai = AISettings(
                enabled: item["enabled"] as! Bool,
                provider: AIProvider(rawValue: item["provider"] as! String)!,
                endpoint: item["endpoint"] as! String,
                model: ""
            )
            XCTAssertEqual(NetworkGate.mayContactNetwork(settings), item["mayContact"] as? Bool, name)
            switch AIActionGuard.authorize(settings: settings, clipIsSensitive: item["sensitive"] as! Bool) {
            case .denied(let message):
                XCTAssertEqual(message, item["denied"] as? String, name)
            case .allowed(_, let endpoint):
                XCTAssertEqual(endpoint, item["allowedEndpoint"] as? String, name)
            }
        }
    }

    private func checkHash() {
        for item in array("hash") {
            let name = item["name"] as! String
            let hex: String
            if let text = item["clipText"] as? String {
                hex = ContentHash.clip(text: text, imageData: nil, filePaths: [])
            } else if let text = item["text"] as? String {
                hex = ContentHash.sha256Hex(text)
            } else {
                hex = ContentHash.sha256Hex(Data())
            }
            XCTAssertEqual(hex, item["hex"] as? String, name)
        }
    }

    private func checkHistory() {
        for item in array("history") {
            let name = item["name"] as! String
            let clips = historyClips(item["clips"] as! [[String: Any]])
            let kind = (item["kind"] as? String).flatMap(ClipKind.init(rawValue:))
            let filtered = HistoryQuery.filter(clips, search: item["search"] as! String, kind: kind)
            XCTAssertEqual(filtered.map { $0.plainText ?? "" }, item["expect"] as? [String] ?? [], name)
        }
    }

    private func checkRetention() {
        for item in array("retention") {
            let name = item["name"] as! String
            let clips = historyClips(item["clips"] as! [[String: Any]])
            let kept = Retention.pruned(
                clips,
                countLimit: item["countLimit"] as! Int,
                dayLimit: item["dayLimit"] as! Int,
                now: Fixtures.date(item["now"] as! String)
            )
            XCTAssertEqual(kept.map { $0.plainText ?? "" }, item["expect"] as? [String] ?? [], name)
        }
    }

    private func checkStore() throws {
        for item in array("store") {
            let name = item["name"] as! String
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("active-clipboard-\(name)-\(UUID().uuidString)", isDirectory: true)
            let store = try AppStore(root: root)
            defer { try? FileManager.default.removeItem(at: root) }
            var settings = AppSettings.default
            if let count = item["retentionCount"] as? Int {
                settings.retentionCount = count
            }
            if let days = item["retentionDays"] as? Int {
                settings.retentionDays = days
            }
            try store.saveSettings(settings)
            for step in item["steps"] as! [[String: Any]] {
                try run(step, store: store, settings: &settings, name: name)
            }
        }
    }

    private func run(_ step: [String: Any], store: AppStore, settings: inout AppSettings, name: String) throws {
        switch step["op"] as! String {
        case "ingest":
            let now = Fixtures.date(step["now"] as! String)
            let draft = ClipDraft(
                plainText: step["plainText"] as? String,
                filePaths: step["filePaths"] as? [String] ?? [],
                pasteboardTypes: step["pasteboardTypes"] as? [String] ?? [],
                sourceAppName: step["sourceAppName"] as? String,
                sourceBundleID: step["sourceBundleID"] as? String
            )
            switch try store.ingest(draft, settings: settings, now: now) {
            case .rejected(let reason):
                XCTAssertEqual(step["kind"] as? String, "rejected", name)
                XCTAssertEqual(reason.rawValue, step["reason"] as? String, name)
            case .ignoredEmpty:
                XCTAssertEqual(step["kind"] as? String, "ignoredEmpty", name)
            case .stored(let clip):
                XCTAssertEqual(step["kind"] as? String, "stored", name)
                assertClip(clip, step: step, name: name)
            case .refreshed(let clip):
                XCTAssertEqual(step["kind"] as? String, "refreshed", name)
                assertClip(clip, step: step, name: name)
                if let source = step["sourceAppName"] as? String {
                    XCTAssertEqual(clip.sourceAppName, source, name)
                }
            }
        case "count":
            XCTAssertEqual(store.loadClips(now: Fixtures.date(step["now"] as! String)).count, step["expect"] as? Int, name)
        case "pin":
            let now = Fixtures.date(step["now"] as! String)
            let clip = try XCTUnwrap(store.loadClips(now: now).first { $0.plainText == step["plainText"] as? String })
            _ = try store.setPinned(id: clip.id, pinned: step["pinned"] as! Bool, now: now)
        case "order":
            let texts = store.loadClips(now: Fixtures.date(step["now"] as! String)).map { $0.plainText ?? "" }
            XCTAssertEqual(texts, step["plainTexts"] as? [String], name)
        case "saveDefaultSettings":
            settings = .default
            try store.saveSettings(settings)
        case "stripSettings":
            let data = try Data(contentsOf: store.settingsURL)
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            for key in step["keys"] as! [String] {
                object.removeValue(forKey: key)
            }
            try JSONSerialization.data(withJSONObject: object).write(to: store.settingsURL, options: .atomic)
        case "mergeSettings":
            let data = try Data(contentsOf: store.settingsURL)
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            for (key, value) in step where key != "op" {
                object[key] = value
            }
            try JSONSerialization.data(withJSONObject: object).write(to: store.settingsURL, options: .atomic)
        case "expectSettings":
            let loaded = store.loadSettings()
            XCTAssertEqual(loaded.successfulPasteCount, step["successfulPasteCount"] as? Int, name)
            XCTAssertEqual(loaded.tipNudgeDismissedForever, step["tipNudgeDismissedForever"] as? Bool, name)
            XCTAssertEqual(loaded.retentionCount, step["retentionCount"] as? Int, name)
            XCTAssertEqual(loaded.hotkey.display, step["hotkeyDisplay"] as? String, name)
            XCTAssertNil(loaded.firstLaunchAt, name)
        case "seed":
            try store.seedSampleSnippetIfEmpty(now: Fixtures.date(step["now"] as! String))
        case "snippetTitles":
            let loaded = store.loadSnippets(now: Fixtures.date("2026-10-16T15:04:00Z"))
            XCTAssertEqual(loaded.snippets.map(\.title), step["titles"] as? [String], name)
            XCTAssertTrue(loaded.errors.isEmpty, name)
        default:
            XCTFail("unknown op")
        }
    }

    private func assertClip(_ clip: Clip, step: [String: Any], name: String) {
        if let primary = step["primary"] as? String {
            XCTAssertEqual(clip.classification.primary.rawValue, primary, name)
        }
        if let sensitive = step["sensitive"] as? Bool {
            XCTAssertEqual(clip.classification.isSensitive, sensitive, name)
        }
    }

    private func historyClips(_ values: [[String: Any]]) -> [Clip] {
        values.enumerated().map { index, value in
            var clip = textClip(
                id: String(format: "00000000-0000-0000-0000-%012x", index),
                text: value["text"] as! String,
                source: nil,
                at: Fixtures.date(value["updatedAt"] as! String),
                pinned: value["pinned"] as! Bool
            )
            if let expires = value["expiresAt"] as? String {
                clip.expiresAt = Fixtures.date(expires)
            }
            return clip
        }
    }

    private func textClip(id: String, text: String, source: String?, at: Date, pinned: Bool = false) -> Clip {
        Clip(
            id: UUID(uuidString: id)!,
            createdAt: at,
            updatedAt: at,
            sourceAppName: source,
            plainText: text,
            classification: Classifier.classify(ClipInput(plainText: text)),
            pinned: pinned,
            contentHash: ContentHash.clip(text: text, imageData: nil, filePaths: [])
        )
    }

    private func object(_ key: String) -> [String: Any] {
        document[key] as! [String: Any]
    }

    private func array(_ key: String) -> [[String: Any]] {
        document[key] as! [[String: Any]]
    }
}
