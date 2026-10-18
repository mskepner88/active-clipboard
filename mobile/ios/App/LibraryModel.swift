import Foundation
import ActiveClipboardCore
import ActiveClipboardSnippetsKit

@MainActor
final class LibraryModel: ObservableObject {
    @Published private(set) var library: StoredLibrary
    @Published var message: String?
    private let fileURL: URL

    init(directory: URL, now: Date = Date()) {
        fileURL = LibraryStore.fileURL(in: directory)
        var loaded = LibraryStore.load(from: fileURL)
        loaded.noteAppLaunch(now: now)
        library = loaded
        try? LibraryStore.save(loaded, to: fileURL)
    }

    func reload() {
        library = LibraryStore.load(from: fileURL)
    }

    func saveSnippet(_ draft: PastedSnippetDraft) {
        update { LibraryEditing.upsert(draft: draft, in: &$0) }
    }

    func deleteSnippet(id: UUID) {
        update { LibraryEditing.deleteSnippet(id: id, in: &$0) }
    }

    func savePack(_ pack: ContextPack) {
        update { LibraryEditing.upsert(pack: pack, in: &$0) }
    }

    func deletePack(id: UUID) {
        update { LibraryEditing.deletePack(id: id, in: &$0) }
    }

    func dismissNudge() {
        update { $0.coffeeNudgeDismissedForever = true }
    }

    func importData(_ data: Data) {
        do {
            library = try SnippetExchange.merging(data, into: library)
            try LibraryStore.save(library, to: fileURL)
            message = "Imported snippets."
        } catch {
            message = "Could not import that file."
        }
    }

    func exportData() -> Data? {
        try? SnippetExchange.exportData(library)
    }

    private func update(_ block: (inout StoredLibrary) -> Void) {
        var copy = library
        let disk = LibraryStore.load(from: fileURL)
        copy.successfulInsertCount = max(copy.successfulInsertCount, disk.successfulInsertCount)
        if disk.coffeeNudgeDismissedForever {
            copy.coffeeNudgeDismissedForever = true
        }
        block(&copy)
        library = copy
        do {
            try LibraryStore.save(copy, to: fileURL)
        } catch {
            message = "Could not save the library on this iPhone."
        }
    }
}
