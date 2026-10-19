import Foundation
import ActiveClipboardCore

/// On-device snippet library shared by the container app and the keyboard.
/// Dates and snippet fields use the same Codable shape as the Mac app.
public struct StoredLibrary: Codable, Equatable {
    public var snippets: [Snippet]
    public var secretIDs: [UUID]
    public var packs: [ContextPack]
    public var successfulInsertCount: Int
    public var firstLaunchAt: Date?
    public var coffeeNudgeDismissedForever: Bool
    /// True after the first launch has had a chance to add the sample snippet.
    public var didSeed: Bool

    public init(
        snippets: [Snippet] = [],
        secretIDs: [UUID] = [],
        packs: [ContextPack] = [],
        successfulInsertCount: Int = 0,
        firstLaunchAt: Date? = nil,
        coffeeNudgeDismissedForever: Bool = false,
        didSeed: Bool = false
    ) {
        self.snippets = snippets
        self.secretIDs = secretIDs
        self.packs = packs
        self.successfulInsertCount = successfulInsertCount
        self.firstLaunchAt = firstLaunchAt
        self.coffeeNudgeDismissedForever = coffeeNudgeDismissedForever
        self.didSeed = didSeed
    }

    private enum CodingKeys: String, CodingKey {
        case snippets
        case secretIDs
        case packs
        case successfulInsertCount
        case firstLaunchAt
        case coffeeNudgeDismissedForever
        case didSeed
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        snippets = try container.decodeIfPresent([Snippet].self, forKey: .snippets) ?? []
        secretIDs = try container.decodeIfPresent([UUID].self, forKey: .secretIDs) ?? []
        packs = try container.decodeIfPresent([ContextPack].self, forKey: .packs) ?? []
        successfulInsertCount = try container.decodeIfPresent(Int.self, forKey: .successfulInsertCount) ?? 0
        firstLaunchAt = try container.decodeIfPresent(Date.self, forKey: .firstLaunchAt)
        coffeeNudgeDismissedForever = try container.decodeIfPresent(Bool.self, forKey: .coffeeNudgeDismissedForever) ?? false
        didSeed = try container.decodeIfPresent(Bool.self, forKey: .didSeed) ?? false
    }
}

public enum LibraryCoding {
    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

public enum LibraryStore {
    public static func fileURL(in directory: URL) -> URL {
        directory.appendingPathComponent(KeyboardPolicy.libraryFileName)
    }

    public static func load(from url: URL) -> StoredLibrary {
        guard let data = try? Data(contentsOf: url) else {
            return StoredLibrary()
        }
        return (try? LibraryCoding.decoder().decode(StoredLibrary.self, from: data)) ?? StoredLibrary()
    }

    public static func save(_ library: StoredLibrary, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        var normalized = library
        normalized.secretIDs = LibraryEditing.sortedIDs(library.secretIDs)
        normalized.snippets = LibraryEditing.sortedSnippets(library.snippets)
        normalized.packs = LibraryEditing.sortedPacks(library.packs)
        let data = try LibraryCoding.encoder().encode(normalized)
        try data.write(to: url, options: .atomic)
    }
}

public enum LibrarySeed {
    /// Same starter the Mac app writes when the snippet folder is empty.
    public static func sample(now: Date = Date()) -> Snippet {
        let id = UUID()
        let title = "Task handoff"
        return Snippet(
            id: id,
            title: title,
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
            filename: SnippetFilenames.make(title: title, id: id)
        )
    }
}

public extension StoredLibrary {
    mutating func noteAppLaunch(now: Date) {
        if firstLaunchAt == nil {
            firstLaunchAt = now
        }
        if !didSeed {
            snippets = [LibrarySeed.sample(now: now)]
            didSeed = true
        }
    }

    mutating func recordInsert() {
        successfulInsertCount += 1
    }

    func nudgeIsEligible(now: Date) -> Bool {
        TipJarNudge.isEligible(
            successfulPasteCount: successfulInsertCount,
            firstLaunchAt: firstLaunchAt,
            now: now,
            dismissedForever: coffeeNudgeDismissedForever
        )
    }

    func isFlaggedSecret(_ id: UUID) -> Bool {
        secretIDs.contains(id)
    }
}
