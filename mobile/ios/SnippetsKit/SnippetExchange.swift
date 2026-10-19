import Foundation
import ActiveClipboardCore

/// JSON file for moving snippets and packs to and from the Mac app.
/// Snippet objects use `Snippet`'s Codable keys. `markdownFiles` is the same text the Mac app stores under `snippets/`.
public struct SnippetExchangeDocument: Codable, Equatable {
    public var format: String
    public var version: Int
    public var snippets: [Snippet]
    public var secretIDs: [UUID]
    public var packs: [ContextPack]
    public var markdownFiles: [String: String]

    public init(
        format: String = KeyboardPolicy.exchangeFormat,
        version: Int = KeyboardPolicy.exchangeVersion,
        snippets: [Snippet],
        secretIDs: [UUID],
        packs: [ContextPack],
        markdownFiles: [String: String]
    ) {
        self.format = format
        self.version = version
        self.snippets = snippets
        self.secretIDs = secretIDs
        self.packs = packs
        self.markdownFiles = markdownFiles
    }
}

public enum SnippetExchangeError: Error, Equatable {
    case unrecognized
    case unsupportedVersion(Int)
}

public enum SnippetExchange {
    public static func document(from library: StoredLibrary) -> SnippetExchangeDocument {
        var files: [String: String] = [:]
        for snippet in library.snippets {
            files[snippet.filename] = SnippetMarkdown.serialize(snippet)
        }
        return SnippetExchangeDocument(
            snippets: library.snippets,
            secretIDs: LibraryEditing.sortedIDs(library.secretIDs),
            packs: library.packs,
            markdownFiles: files
        )
    }

    public static func exportData(_ library: StoredLibrary) throws -> Data {
        try LibraryCoding.encoder().encode(document(from: library))
    }

    /// Merge an export file, a JSON array of snippets, one snippet object, or a Mac `.md` snippet.
    /// Nudge fields on the destination library are left alone.
    public static func merging(_ data: Data, into library: StoredLibrary, now: Date = Date()) throws -> StoredLibrary {
        if let text = String(data: data, encoding: .utf8), looksLikeMarkdown(text), !looksLikeJSON(text) {
            return mergingMarkdown(text, filename: "imported.md", into: library, now: now)
        }
        if let document = try? LibraryCoding.decoder().decode(SnippetExchangeDocument.self, from: data),
           !document.format.isEmpty {
            guard document.format == KeyboardPolicy.exchangeFormat else {
                throw SnippetExchangeError.unrecognized
            }
            guard document.version == KeyboardPolicy.exchangeVersion else {
                throw SnippetExchangeError.unsupportedVersion(document.version)
            }
            return mergeDocument(document, into: library)
        }
        if let snippets = try? LibraryCoding.decoder().decode([Snippet].self, from: data) {
            return mergeDocument(
                SnippetExchangeDocument(snippets: snippets, secretIDs: [], packs: [], markdownFiles: [:]),
                into: library
            )
        }
        if let snippet = try? LibraryCoding.decoder().decode(Snippet.self, from: data) {
            return mergeDocument(
                SnippetExchangeDocument(snippets: [snippet], secretIDs: [], packs: [], markdownFiles: [:]),
                into: library
            )
        }
        if let text = String(data: data, encoding: .utf8), !looksLikeJSON(text) {
            return mergingMarkdown(text, filename: "imported.md", into: library, now: now)
        }
        throw SnippetExchangeError.unrecognized
    }

    public static func mergingMarkdown(
        _ text: String,
        filename: String,
        into library: StoredLibrary,
        now: Date = Date()
    ) -> StoredLibrary {
        let parsed = SnippetMarkdown.parse(text, filename: filename, now: now)
        let draft = PastedSnippetDraft(
            snippet: parsed,
            flaggedSecret: SnippetDrafting.shouldFlag(body: parsed.body, userFlag: false)
        )
        var copy = library
        LibraryEditing.upsert(draft: draft, in: &copy)
        return copy
    }

    private static func mergeDocument(_ document: SnippetExchangeDocument, into library: StoredLibrary) -> StoredLibrary {
        var copy = library
        var secret = Set(document.secretIDs)
        for snippet in document.snippets {
            if SnippetDrafting.shouldFlag(body: snippet.body, userFlag: secret.contains(snippet.id)) {
                secret.insert(snippet.id)
            }
            let draft = PastedSnippetDraft(snippet: snippet, flaggedSecret: secret.contains(snippet.id) || SnippetDrafting.shouldFlag(body: snippet.body, userFlag: false))
            LibraryEditing.upsert(draft: draft, in: &copy)
        }
        let knownIDs = Set(document.snippets.map(\.id))
        let knownNames = Set(document.snippets.map(\.filename))
        for (filename, markdown) in document.markdownFiles.sorted(by: { $0.key < $1.key }) {
            let parsed = SnippetMarkdown.parse(markdown, filename: filename)
            if knownIDs.contains(parsed.id) || knownNames.contains(filename) {
                continue
            }
            let draft = PastedSnippetDraft(
                snippet: parsed,
                flaggedSecret: SnippetDrafting.shouldFlag(body: parsed.body, userFlag: secret.contains(parsed.id))
            )
            LibraryEditing.upsert(draft: draft, in: &copy)
        }
        for pack in document.packs {
            LibraryEditing.upsert(pack: pack, in: &copy)
        }
        return copy
    }

    private static func looksLikeJSON(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.hasPrefix("{") || trimmed.hasPrefix("[")
    }

    private static func looksLikeMarkdown(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("---")
    }
}
