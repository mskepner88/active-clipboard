import Foundation

public enum IngestResult: Equatable {
    case rejected(PrivacyRejection)
    case ignoredEmpty
    case stored(Clip)
    case refreshed(Clip)
}

public struct SnippetLoadResult: Equatable {
    public var snippets: [Snippet]
    public var errors: [String]

    public init(snippets: [Snippet], errors: [String]) {
        self.snippets = snippets
        self.errors = errors
    }
}

public enum StoreError: Error, Equatable {
    case message(String)
}

extension StoreError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .message(let text): return text
        }
    }
}

public final class AppStore {
    public let root: URL

    public init(root: URL) throws {
        self.root = root
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: root.appendingPathComponent("images", isDirectory: true), withIntermediateDirectories: true)
        try fileManager.createDirectory(at: root.appendingPathComponent("snippets", isDirectory: true), withIntermediateDirectories: true)
        try fileManager.createDirectory(at: root.appendingPathComponent("packs", isDirectory: true), withIntermediateDirectories: true)
    }

    public var historyURL: URL { root.appendingPathComponent("history.json") }
    public var settingsURL: URL { root.appendingPathComponent("settings.json") }
    public var snippetsURL: URL { root.appendingPathComponent("snippets", isDirectory: true) }
    public var packsURL: URL { root.appendingPathComponent("packs", isDirectory: true) }
    public var imagesURL: URL { root.appendingPathComponent("images", isDirectory: true) }

    // MARK: Settings

    public func loadSettings() -> AppSettings {
        do {
            let data = try Data(contentsOf: settingsURL)
            return try JSONFiles.decoder().decode(AppSettings.self, from: data)
        } catch {
            NSLog("Active Clipboard: could not read settings (\(error.localizedDescription)); using defaults")
            return .default
        }
    }

    public func saveSettings(_ settings: AppSettings) throws {
        try JSONFiles.write(settings, to: settingsURL)
    }

    // MARK: History

    public func loadClips(now: Date = Date()) -> [Clip] {
        let decoded: [Clip]
        do {
            let data = try Data(contentsOf: historyURL)
            decoded = try JSONFiles.decoder().decode([Clip].self, from: data)
        } catch let error where (error as? CocoaError)?.code == .fileNoSuchFile {
            return []
        } catch {
            NSLog("Active Clipboard: could not read history (\(error.localizedDescription)); starting empty")
            return []
        }
        let fresh = decoded.filter { clip in
            guard let expires = clip.expiresAt else { return true }
            return expires > now
        }
        if fresh.count != decoded.count {
            try? saveClips(fresh)
            removeOrphanImages(keeping: fresh)
        }
        return HistoryQuery.sorted(fresh)
    }

    public func saveClips(_ clips: [Clip]) throws {
        try JSONFiles.write(HistoryQuery.sorted(clips), to: historyURL)
    }

    @discardableResult
    public func ingest(_ draft: ClipDraft, settings: AppSettings, now: Date = Date()) throws -> IngestResult {
        switch PrivacyFilter.verdict(for: draft, policy: settings.privacy) {
        case .reject(let reason):
            return .rejected(reason)
        case .allow:
            break
        }

        let text = draft.plainText ?? draft.urlString
        let hasImage = draft.imageData?.isEmpty == false
        let hasFiles = !draft.filePaths.isEmpty
        let hasText = text?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        if !hasImage && !hasFiles && !hasText {
            return .ignoredEmpty
        }

        let classification = Classifier.classify(draft.input)
        let hash = ContentHash.clip(text: text, imageData: draft.imageData, filePaths: draft.filePaths)
        var clips = loadClips(now: now)

        if let index = clips.firstIndex(where: { $0.contentHash == hash }) {
            let existingID = clips[index].id
            clips[index].updatedAt = now
            if let name = draft.sourceAppName {
                clips[index].sourceAppName = name
            }
            if let bundle = draft.sourceBundleID {
                clips[index].sourceBundleID = bundle
            }
            clips[index].classification = classification
            clips[index].expiresAt = PrivacyFilter.expiresAt(
                createdAt: now,
                sensitive: classification.isSensitive,
                policy: settings.privacy
            )
            clips = Retention.pruned(
                clips,
                countLimit: settings.retentionCount,
                dayLimit: settings.retentionDays,
                now: now
            )
            try saveClips(clips)
            if let updated = clips.first(where: { $0.id == existingID }) {
                return .refreshed(updated)
            }
            return .ignoredEmpty
        }

        let id = UUID()
        var imagePath: String?
        if let data = draft.imageData, !data.isEmpty {
            imagePath = try writeImage(data, id: id)
        }
        let clip = Clip(
            id: id,
            createdAt: now,
            updatedAt: now,
            sourceAppName: draft.sourceAppName,
            sourceBundleID: draft.sourceBundleID,
            plainText: draft.plainText,
            html: draft.html,
            urlString: draft.urlString,
            imageRelativePath: imagePath,
            filePaths: draft.filePaths,
            classification: classification,
            pinned: false,
            contentHash: hash,
            expiresAt: PrivacyFilter.expiresAt(
                createdAt: now,
                sensitive: classification.isSensitive,
                policy: settings.privacy
            )
        )
        clips.append(clip)
        clips = Retention.pruned(
            clips,
            countLimit: settings.retentionCount,
            dayLimit: settings.retentionDays,
            now: now
        )
        try saveClips(clips)
        removeOrphanImages(keeping: clips)
        if let stored = clips.first(where: { $0.id == id }) {
            return .stored(stored)
        }
        return .ignoredEmpty
    }

    @discardableResult
    public func setPinned(id: UUID, pinned: Bool, now: Date = Date()) throws -> Clip? {
        var clips = loadClips(now: now)
        guard let index = clips.firstIndex(where: { $0.id == id }) else { return nil }
        clips[index].pinned = pinned
        clips[index].updatedAt = now
        try saveClips(clips)
        return clips[index]
    }

    public func deleteClip(id: UUID, now: Date = Date()) throws {
        var clips = loadClips(now: now)
        if let clip = clips.first(where: { $0.id == id }), let relative = clip.imageRelativePath {
            try? FileManager.default.removeItem(at: root.appendingPathComponent(relative))
        }
        clips.removeAll { $0.id == id }
        try saveClips(clips)
    }

    public func applyRetention(settings: AppSettings, now: Date = Date()) throws -> [Clip] {
        let pruned = Retention.pruned(
            loadClips(now: now),
            countLimit: settings.retentionCount,
            dayLimit: settings.retentionDays,
            now: now
        )
        try saveClips(pruned)
        removeOrphanImages(keeping: pruned)
        return pruned
    }

    public func loadImage(relativePath: String) -> Data? {
        let url = root.appendingPathComponent(relativePath)
        return try? Data(contentsOf: url)
    }

    private func writeImage(_ data: Data, id: UUID) throws -> String {
        let relative = "images/\(id.uuidString).png"
        try data.write(to: root.appendingPathComponent(relative), options: .atomic)
        return relative
    }

    private func removeOrphanImages(keeping clips: [Clip]) {
        let keep = Set(clips.compactMap(\.imageRelativePath))
        guard let files = try? FileManager.default.contentsOfDirectory(at: imagesURL, includingPropertiesForKeys: nil) else {
            return
        }
        for file in files {
            let relative = "images/\(file.lastPathComponent)"
            if !keep.contains(relative) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    // MARK: Snippets

    public func loadSnippets(now: Date = Date()) -> SnippetLoadResult {
        guard let files = try? FileManager.default.contentsOfDirectory(at: snippetsURL, includingPropertiesForKeys: nil) else {
            return SnippetLoadResult(snippets: [], errors: [])
        }
        var snippets: [Snippet] = []
        var errors: [String] = []
        for file in files where file.pathExtension.lowercased() == "md" {
            do {
                let data = try Data(contentsOf: file)
                guard let text = String(data: data, encoding: .utf8) else {
                    errors.append("\(file.lastPathComponent) is not UTF-8 text")
                    continue
                }
                let snippet = SnippetMarkdown.parse(text, filename: file.lastPathComponent, now: now)
                guard !snippet.body.isEmpty else {
                    errors.append("\(file.lastPathComponent) is empty")
                    continue
                }
                snippets.append(snippet)
            } catch {
                errors.append("\(file.lastPathComponent) could not be read (\(error.localizedDescription))")
            }
        }
        snippets.sort { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt { return lhs.updatedAt > rhs.updatedAt }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
        return SnippetLoadResult(snippets: snippets, errors: errors)
    }

    public func saveSnippet(_ snippet: Snippet) throws {
        let existing = loadSnippets().snippets
        for other in existing where other.id == snippet.id && other.filename != snippet.filename {
            try? FileManager.default.removeItem(at: snippetsURL.appendingPathComponent(other.filename))
        }
        let url = snippetsURL.appendingPathComponent(snippet.filename)
        guard let data = SnippetMarkdown.serialize(snippet).data(using: .utf8) else {
            throw StoreError.message("Could not encode snippet \(snippet.title)")
        }
        try data.write(to: url, options: .atomic)
    }

    public func deleteSnippet(id: UUID) throws {
        let existing = loadSnippets().snippets
        for snippet in existing where snippet.id == id {
            try FileManager.default.removeItem(at: snippetsURL.appendingPathComponent(snippet.filename))
        }
    }

    public func seedSampleSnippetIfEmpty(now: Date = Date()) throws {
        let existing = loadSnippets(now: now)
        guard existing.snippets.isEmpty, existing.errors.isEmpty else { return }
        let id = UUID()
        let snippet = Snippet(
            id: id,
            title: "Task handoff",
            body: """
            Requester: {{requester}}
            Desired outcome: {{outcome}}

            Clipboard context:
            {{clipboard}}

            Date: {{date}}
            """,
            tags: ["handoff", "prompt"],
            notes: "Use when carrying a task between AI tools. Fill the variables, then paste.",
            createdAt: now,
            updatedAt: now,
            filename: SnippetFilenames.make(title: "Task handoff", id: id)
        )
        try saveSnippet(snippet)
    }

    // MARK: Packs

    public func loadPacks() -> [ContextPack] {
        guard let files = try? FileManager.default.contentsOfDirectory(at: packsURL, includingPropertiesForKeys: nil) else {
            return []
        }
        let packs: [ContextPack] = files.compactMap { file in
            guard file.pathExtension.lowercased() == "json",
                  let data = try? Data(contentsOf: file),
                  let pack = try? JSONFiles.decoder().decode(ContextPack.self, from: data)
            else { return nil }
            return pack
        }
        return packs.sorted { $0.updatedAt > $1.updatedAt }
    }

    public func savePack(_ pack: ContextPack) throws {
        let url = packsURL.appendingPathComponent("\(pack.id.uuidString).json")
        try JSONFiles.write(pack, to: url)
    }

    public func deletePack(id: UUID) throws {
        let url = packsURL.appendingPathComponent("\(id.uuidString).json")
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }
}

enum JSONFiles {
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func write<T: Encodable>(_ value: T, to url: URL) throws {
        let data = try encoder().encode(value)
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            throw StoreError.message("Could not save \(url.lastPathComponent). Check that the folder exists and you have permission to write to it. (\(error.localizedDescription))")
        }
    }
}
