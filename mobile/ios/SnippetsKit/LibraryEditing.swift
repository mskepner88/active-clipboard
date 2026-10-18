import Foundation
import ActiveClipboardCore

public struct PastedSnippetDraft: Equatable {
    public var snippet: Snippet
    public var flaggedSecret: Bool

    public init(snippet: Snippet, flaggedSecret: Bool) {
        self.snippet = snippet
        self.flaggedSecret = flaggedSecret
    }
}

public enum SnippetPreview {
    public static let mask = "••••••••"

    /// Flagged secrets and detected tokens are masked in the keyboard. The stored body is unchanged.
    public static func showsMask(body: String, flaggedSecret: Bool) -> Bool {
        if flaggedSecret {
            return true
        }
        return !PrivacyFilter.detectSecrets(in: body).isEmpty
    }

    public static func subtitle(body: String, flaggedSecret: Bool, maxCharacters: Int = 80) -> String {
        if showsMask(body: body, flaggedSecret: flaggedSecret) {
            return mask
        }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = trimmed.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        return truncate(line, maxCharacters: maxCharacters)
    }

    /// Search text for a secret snippet does not include the raw body.
    public static func searchText(snippet: Snippet, flaggedSecret: Bool) -> String {
        var parts = [snippet.title, snippet.notes]
        parts.append(contentsOf: snippet.tags)
        if showsMask(body: snippet.body, flaggedSecret: flaggedSecret) {
            parts.append("secret")
        } else {
            parts.append(snippet.body)
        }
        return parts.joined(separator: "\n")
    }

    public static func packShowsMask(_ pack: ContextPack) -> Bool {
        pack.items.contains { item in
            showsMask(body: item.body, flaggedSecret: false) || showsMask(body: item.title, flaggedSecret: false)
        }
    }

    public static func packSubtitle(_ pack: ContextPack, maxCharacters: Int = 80) -> String {
        if packShowsMask(pack) {
            return mask
        }
        let rendered = pack.items.first?.body ?? pack.notes
        return subtitle(body: rendered, flaggedSecret: false, maxCharacters: maxCharacters)
    }

    private static func truncate(_ text: String, maxCharacters: Int) -> String {
        if text.count <= maxCharacters {
            return text
        }
        let end = text.index(text.startIndex, offsetBy: max(0, maxCharacters - 1))
        return String(text[..<end]) + "…"
    }
}

public enum SnippetDrafting {
    public static func parseTags(_ text: String) -> [String] {
        text
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    public static func normalizedTitle(_ title: String, body: String) -> String {
        var cleaned = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty {
            let first = body.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
            cleaned = first.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if cleaned.count > 60 {
            cleaned = String(cleaned.prefix(60)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return cleaned.isEmpty ? "Snippet" : cleaned
    }

    /// Detected tokens are always flagged, so a paste of an API key cannot show in the clear.
    public static func shouldFlag(body: String, userFlag: Bool) -> Bool {
        userFlag || !PrivacyFilter.detectSecrets(in: body).isEmpty
    }

    public static func make(
        title: String,
        body: String,
        tags: [String] = [],
        notes: String = "",
        userFlag: Bool = false,
        now: Date,
        id: UUID = UUID()
    ) -> PastedSnippetDraft {
        let cleaned = normalizedTitle(title, body: body)
        let snippet = Snippet(
            id: id,
            title: cleaned,
            body: body,
            tags: tags,
            notes: notes,
            createdAt: now,
            updatedAt: now,
            filename: SnippetFilenames.make(title: cleaned, id: id)
        )
        return PastedSnippetDraft(snippet: snippet, flaggedSecret: shouldFlag(body: body, userFlag: userFlag))
    }

    public static func edited(
        existing: Snippet,
        title: String,
        body: String,
        tags: [String],
        notes: String,
        userFlag: Bool,
        now: Date
    ) -> PastedSnippetDraft {
        let cleaned = normalizedTitle(title, body: body)
        let snippet = Snippet(
            id: existing.id,
            title: cleaned,
            body: body,
            tags: tags,
            notes: notes,
            createdAt: existing.createdAt,
            updatedAt: now,
            filename: SnippetFilenames.make(title: cleaned, id: existing.id)
        )
        return PastedSnippetDraft(snippet: snippet, flaggedSecret: shouldFlag(body: body, userFlag: userFlag))
    }

    /// A manual paste into the container app. Empty text is not a snippet.
    public static func fromPaste(_ pasted: String, now: Date = Date()) -> PastedSnippetDraft? {
        let body = pasted
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return make(title: "", body: body, userFlag: false, now: now)
    }
}

public enum LibraryEditing {
    public static func sortedIDs(_ ids: [UUID]) -> [UUID] {
        var seen = Set<UUID>()
        return ids
            .sorted { $0.uuidString < $1.uuidString }
            .filter { seen.insert($0).inserted }
    }

    public static func sortedSnippets(_ snippets: [Snippet]) -> [Snippet] {
        snippets.sorted { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }

    public static func sortedPacks(_ packs: [ContextPack]) -> [ContextPack] {
        packs.sorted { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
    }

    public static func upsert(draft: PastedSnippetDraft, in library: inout StoredLibrary) {
        if let index = library.snippets.firstIndex(where: { $0.id == draft.snippet.id }) {
            library.snippets[index] = draft.snippet
        } else {
            library.snippets.append(draft.snippet)
        }
        if draft.flaggedSecret {
            if !library.secretIDs.contains(draft.snippet.id) {
                library.secretIDs.append(draft.snippet.id)
            }
        } else {
            library.secretIDs.removeAll { $0 == draft.snippet.id }
        }
        library.secretIDs = sortedIDs(library.secretIDs)
        library.snippets = sortedSnippets(library.snippets)
    }

    public static func deleteSnippet(id: UUID, in library: inout StoredLibrary) {
        library.snippets.removeAll { $0.id == id }
        library.secretIDs.removeAll { $0 == id }
    }

    public static func upsert(pack: ContextPack, in library: inout StoredLibrary) {
        if let index = library.packs.firstIndex(where: { $0.id == pack.id }) {
            library.packs[index] = pack
        } else {
            library.packs.append(pack)
        }
        library.packs = sortedPacks(library.packs)
    }

    public static func deletePack(id: UUID, in library: inout StoredLibrary) {
        library.packs.removeAll { $0.id == id }
    }

    public static func matchingSnippets(_ library: StoredLibrary, query: String) -> [Snippet] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let sorted = sortedSnippets(library.snippets)
        guard !needle.isEmpty else { return sorted }
        return sorted.filter { snippet in
            SnippetPreview.searchText(snippet: snippet, flaggedSecret: library.isFlaggedSecret(snippet.id))
                .localizedCaseInsensitiveContains(needle)
        }
    }

    public static func matchingPacks(_ library: StoredLibrary, query: String) -> [ContextPack] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let sorted = sortedPacks(library.packs)
        guard !needle.isEmpty else { return sorted }
        return sorted.filter { pack in
            if pack.title.localizedCaseInsensitiveContains(needle) || pack.notes.localizedCaseInsensitiveContains(needle) {
                return true
            }
            if SnippetPreview.packShowsMask(pack) {
                return false
            }
            return pack.items.contains { item in
                item.title.localizedCaseInsensitiveContains(needle) || item.body.localizedCaseInsensitiveContains(needle)
            }
        }
    }
}

public enum KeyboardInsertion {
    /// The keyboard does not read the system clipboard. That read is what Allow Full Access is for.
    public static func context(values: [String: String], now: Date, timeZone: TimeZone) -> SnippetContext {
        SnippetContext(
            clipboard: "",
            selection: "",
            date: now,
            timeZone: timeZone,
            values: values
        )
    }

    public static func needsFillIn(_ snippet: Snippet) -> Bool {
        !SnippetEngine.userVariables(in: snippet.body).isEmpty
    }

    public static func userVariableNames(_ snippet: Snippet) -> [String] {
        SnippetEngine.userVariables(in: snippet.body).map(\.name)
    }

    public static func snippetText(_ snippet: Snippet, context: SnippetContext) -> String {
        SnippetEngine.render(snippet.body, context: context)
    }

    public static func packText(_ pack: ContextPack, timeZone: TimeZone) -> String {
        PackRenderer.render(pack, options: PackRenderOptions(timeZone: timeZone))
    }

    public static func needsSecretConfirm(body: String, flaggedSecret: Bool) -> Bool {
        SnippetPreview.showsMask(body: body, flaggedSecret: flaggedSecret)
    }
}
