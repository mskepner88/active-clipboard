import ActiveClipboardCore
import AppKit
import SwiftUI

enum PanelTab: String, CaseIterable, Identifiable {
    case history
    case snippets
    case packs

    var id: String { rawValue }

    var title: String {
        switch self {
        case .history: return "History"
        case .snippets: return "Snippets"
        case .packs: return "Packs"
        }
    }
}

enum PastePayload: Equatable {
    case text(String)
    case image(Data)
    case files([String])
}

final class AppModel: ObservableObject {
    let store: AppStore

    @Published var clips: [Clip] = []
    @Published var snippets: [Snippet] = []
    @Published var snippetErrors: [String] = []
    @Published var packs: [ContextPack] = []
    @Published var settings: AppSettings
    @Published var search = ""
    @Published var kindFilter: ClipKind?
    @Published var selectedClipID: UUID?
    @Published var selectedSnippetID: UUID?
    @Published var tab: PanelTab = .history
    @Published var statusMessage: String?
    @Published var hotkeyWarning: String?
    @Published var isRecordingHotkey = false
    @Published var packTemplate: PackTemplate = .plainBundle
    @Published var packTitle = "Context pack"
    @Published var packSelection: Set<UUID> = []
    @Published var packSections: [UUID: HandoffSection] = [:]
    @Published var showVariableSheet = false
    @Published var variableDraft: [String: String] = [:]
    @Published var pendingSnippet: Snippet?
    @Published var editor: Snippet?
    @Published var panelGeneration = 0
    @Published var denylistText = ""

    private var thumbnailCache: [String: NSImage] = [:]

    var previousApp: NSRunningApplication?
    var onShowPanel: (() -> Void)?
    var onTogglePanel: (() -> Void)?
    var onHidePanel: (() -> Void)?
    var onShowSettings: (() -> Void)?
    var onHUD: ((String) -> Void)?
    var onRegisterHotkey: ((HotkeyConfig) -> Void)?
    var onPaste: ((PastePayload) -> Void)?
    var onLaunchAtLogin: ((Bool) -> String?)?

    init(store: AppStore) {
        self.store = store
        settings = store.loadSettings()
        denylistText = Self.denylistString(settings.privacy)
    }

    var filteredClips: [Clip] {
        HistoryQuery.filter(clips, search: search, kind: kindFilter)
    }

    var selectedClip: Clip? {
        clips.first { $0.id == selectedClipID }
    }

    func thumbnail(for clip: Clip, fitting maxSize: NSSize) -> NSImage? {
        guard let path = clip.imageRelativePath else { return nil }
        let key = "\(clip.id.uuidString)-\(Int(maxSize.width))x\(Int(maxSize.height))"
        if let cached = thumbnailCache[key] {
            return cached
        }
        guard let data = store.loadImage(relativePath: path), let image = NSImage(data: data) else {
            return nil
        }
        let fitted = image.fittedThumbnail(maxSize: maxSize)
        thumbnailCache[key] = fitted
        return fitted
    }

    func reload() {
        thumbnailCache.removeAll()
        clips = store.loadClips()
        let loaded = store.loadSnippets()
        snippets = loaded.snippets
        snippetErrors = loaded.errors
        packs = store.loadPacks()
        keepSelectionVisible()
    }

    func showPanel() {
        onShowPanel?()
    }

    func togglePanel() {
        onTogglePanel?()
    }

    func hidePanel() {
        onHidePanel?()
    }

    func showSettings() {
        onShowSettings?()
    }

    var showsCoffeeNudge: Bool {
        TipJarNudge.isEligible(
            successfulPasteCount: settings.successfulPasteCount,
            firstLaunchAt: settings.firstLaunchAt,
            now: Date(),
            dismissedForever: settings.coffeeNudgeDismissedForever
        )
    }

    func noteFirstLaunchIfNeeded(now: Date = Date()) {
        guard settings.firstLaunchAt == nil else { return }
        updateSettings { $0.firstLaunchAt = now }
    }

    func recordSuccessfulPaste() {
        updateSettings { $0.successfulPasteCount += 1 }
    }

    func dismissCoffeeNudge() {
        guard !settings.coffeeNudgeDismissedForever else { return }
        updateSettings { $0.coffeeNudgeDismissedForever = true }
    }

    /// Opens the tip jar in the default browser and retires the one-time nudge.
    func openBuyMeACoffee() {
        ExternalLinks.open(Brand.buyMeACoffeeURL)
        dismissCoffeeNudge()
    }

    func openAlsoFromSkeptacularApps() {
        ExternalLinks.open(Brand.alsoFromURL)
    }

    private func deliverPaste(_ payload: PastePayload) {
        recordSuccessfulPaste()
        onHidePanel?()
        onPaste?(payload)
    }

    func ingest(_ draft: ClipDraft) {
        do {
            let result = try store.ingest(draft, settings: settings)
            switch result {
            case .stored, .refreshed:
                reload()
                onHUD?("Copied")
            case .rejected, .ignoredEmpty:
                break
            }
        } catch {
            statusMessage = "Could not save clipboard history."
        }
    }

    func keepSelectionVisible() {
        let visible = filteredClips
        if !visible.contains(where: { $0.id == selectedClipID }) {
            selectedClipID = visible.first?.id
        }
    }

    func moveSelection(_ delta: Int) {
        guard tab == .history else { return }
        let items = filteredClips
        guard !items.isEmpty else { return }
        let current = items.firstIndex { $0.id == selectedClipID } ?? 0
        let next = min(max(0, current + delta), items.count - 1)
        selectedClipID = items[next].id
    }

    func confirmKey() {
        switch tab {
        case .history:
            if let clip = selectedClip {
                paste(clip, transform: nil)
            }
        case .snippets:
            if let snippet = snippets.first(where: { $0.id == selectedSnippetID }) {
                beginPaste(snippet)
            }
        case .packs:
            pasteCurrentPack()
        }
    }

    func paste(_ clip: Clip, transform: TransformID?) {
        deliverPaste(payload(for: clip, transform: transform))
    }

    func togglePin(_ clip: Clip) {
        do {
            _ = try store.setPinned(id: clip.id, pinned: !clip.pinned)
            reload()
        } catch {
            statusMessage = "Could not update the pin."
        }
    }

    func deleteClip(_ clip: Clip) {
        do {
            try store.deleteClip(id: clip.id)
            packSelection.remove(clip.id)
            reload()
        } catch {
            statusMessage = "Could not delete the clip."
        }
    }

    func promoteSelected() {
        guard let clip = selectedClip else { return }
        switch SnippetFactory.promote(clip) {
        case .refusedSensitive:
            statusMessage = "Sensitive clips stay out of the snippet library."
        case .snippet(let snippet):
            do {
                try store.saveSnippet(snippet)
                reload()
                tab = .snippets
                selectedSnippetID = snippet.id
                statusMessage = "Saved as a snippet."
            } catch {
                statusMessage = "Could not save the snippet."
            }
        }
    }

    func beginPaste(_ snippet: Snippet) {
        let fields = SnippetEngine.userVariables(in: snippet.body)
        if fields.isEmpty {
            pasteRendered(snippet, values: [:])
            return
        }
        pendingSnippet = snippet
        var draft: [String: String] = [:]
        for field in fields where draft[field.name] == nil {
            draft[field.name] = ""
        }
        variableDraft = draft
        showVariableSheet = true
    }

    func submitVariableSheet() {
        guard let snippet = pendingSnippet else { return }
        showVariableSheet = false
        pasteRendered(snippet, values: variableDraft)
        pendingSnippet = nil
    }

    func pasteRendered(_ snippet: Snippet, values: [String: String]) {
        let newestText = clips.first(where: { !$0.classification.isSensitive })?.plainText ?? ""
        let context = SnippetContext(
            clipboard: newestText,
            selection: "",
            date: Date(),
            timeZone: .current,
            values: values
        )
        deliverPaste(.text(SnippetEngine.render(snippet.body, context: context)))
    }

    func newSnippet() {
        let id = UUID()
        let now = Date()
        editor = Snippet(
            id: id,
            title: "New snippet",
            body: "Write a prompt.\n\n{{clipboard}}\n",
            tags: [],
            notes: "",
            createdAt: now,
            updatedAt: now,
            filename: SnippetFilenames.make(title: "New snippet", id: id)
        )
    }

    func editSelectedSnippet() {
        editor = snippets.first { $0.id == selectedSnippetID }
    }

    func saveEditor(title: String, notes: String, tags: String, body: String) {
        guard var snippet = editor else { return }
        snippet.title = title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Snippet" : title
        snippet.notes = notes
        snippet.body = body
        snippet.tags = tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        snippet.updatedAt = Date()
        do {
            try store.saveSnippet(snippet)
            editor = nil
            reload()
            selectedSnippetID = snippet.id
            tab = .snippets
        } catch {
            statusMessage = "Could not save the snippet."
        }
    }

    func deleteSnippet(_ snippet: Snippet) {
        do {
            try store.deleteSnippet(id: snippet.id)
            if selectedSnippetID == snippet.id {
                selectedSnippetID = nil
            }
            reload()
        } catch {
            statusMessage = "Could not delete the snippet."
        }
    }

    func togglePackSelection(_ clip: Clip) {
        if packSelection.contains(clip.id) {
            packSelection.remove(clip.id)
            packSections[clip.id] = nil
        } else {
            packSelection.insert(clip.id)
            if packSections[clip.id] == nil {
                packSections[clip.id] = .sources
            }
        }
    }

    func currentPack() -> ContextPack {
        let selected = HistoryQuery.sorted(clips.filter { packSelection.contains($0.id) })
        return PackBuilder.make(
            title: packTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Context pack" : packTitle,
            template: packTemplate,
            clips: selected,
            sections: packSections,
            now: Date()
        )
    }

    func pasteCurrentPack() {
        let pack = currentPack()
        guard pack.items.count >= 2 else {
            statusMessage = "Select at least two clips for a context pack."
            return
        }
        let rendered = PackRenderer.render(pack, options: PackRenderOptions(timeZone: .current))
        deliverPaste(.text(rendered))
    }

    func saveCurrentPack() {
        let pack = currentPack()
        guard pack.items.count >= 2 else {
            statusMessage = "Select at least two clips before saving a pack."
            return
        }
        do {
            try store.savePack(pack)
            reload()
            statusMessage = "Saved pack."
        } catch {
            statusMessage = "Could not save the pack."
        }
    }

    func pasteSavedPack(_ pack: ContextPack) {
        deliverPaste(.text(PackRenderer.render(pack, options: PackRenderOptions(timeZone: .current))))
    }

    func deletePack(_ pack: ContextPack) {
        do {
            try store.deletePack(id: pack.id)
            reload()
        } catch {
            statusMessage = "Could not delete the pack."
        }
    }

    func clearUnpinnedHistory() {
        let doomed = clips.filter { !$0.pinned }
        do {
            for clip in doomed {
                try store.deleteClip(id: clip.id)
            }
            reload()
        } catch {
            statusMessage = "Could not clear history."
        }
    }

    func updateSettings(_ mutate: (inout AppSettings) -> Void) {
        mutate(&settings)
        persistSettings()
    }

    func persistSettings() {
        do {
            try store.saveSettings(settings)
            refreshHotkeyWarning()
        } catch {
            statusMessage = "Could not save settings."
        }
    }

    func applyDenylistText() {
        var bundles: [String] = []
        var names: [String] = []
        for raw in denylistText.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if line.contains("."), !line.contains(" ") {
                bundles.append(line)
            } else {
                names.append(line)
            }
        }
        settings.privacy.deniedBundleIDs = bundles
        settings.privacy.deniedAppNames = names
        persistSettings()
        statusMessage = "Updated the app denylist."
    }

    func refreshHotkeyWarning() {
        let conflicts = HotkeyConflictChecker.conflicts(for: settings.hotkey)
        hotkeyWarning = conflicts.isEmpty ? nil : conflicts.map { "\($0.systemShortcut): \($0.reason)." }.joined(separator: " ")
    }

    func captureHotkey(_ event: NSEvent) {
        if event.keyCode == 53 {
            isRecordingHotkey = false
            return
        }
        let modifiersOnly: Set<UInt16> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]
        if modifiersOnly.contains(event.keyCode) {
            return
        }
        let carbon = event.modifierFlags.carbonHotkeyBits
        guard carbon != 0 else {
            statusMessage = "Use at least one modifier key."
            return
        }
        let config = HotkeyConfig(
            keyCode: UInt32(event.keyCode),
            carbonModifiers: carbon,
            display: HotkeyDisplay.string(keyCode: event.keyCode, flags: event.modifierFlags, characters: event.charactersIgnoringModifiers)
        )
        settings.hotkey = config
        isRecordingHotkey = false
        persistSettings()
        onRegisterHotkey?(config)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        if let onLaunchAtLogin, let message = onLaunchAtLogin(enabled) {
            statusMessage = message
            return
        }
        settings.launchAtLogin = enabled
        persistSettings()
    }

    func aiStatus(for clip: Clip?) -> String {
        switch AIActionGuard.authorize(settings: settings, clipIsSensitive: clip?.classification.isSensitive ?? false) {
        case .denied(let reason):
            return reason
        case .allowed:
            return "AI is enabled in Settings, but this build does not send clipboard contents anywhere."
        }
    }

    private func payload(for clip: Clip, transform: TransformID?) -> PastePayload {
        if let transform {
            let text = clip.plainText ?? clip.urlString ?? clip.filePaths.joined(separator: "\n")
            let output = Transforms.apply(
                transform,
                to: TransformContext(plainText: text, html: clip.html, language: clip.classification.language)
            )
            return .text(output)
        }
        switch clip.classification.primary {
        case .image:
            if let path = clip.imageRelativePath, let data = store.loadImage(relativePath: path), !data.isEmpty {
                return .image(data)
            }
        case .file:
            if !clip.filePaths.isEmpty {
                return .files(clip.filePaths)
            }
        default:
            break
        }
        let text = clip.plainText ?? clip.urlString ?? clip.filePaths.joined(separator: "\n")
        return .text(text)
    }

    private static func denylistString(_ policy: PrivacyPolicy) -> String {
        (policy.deniedBundleIDs + policy.deniedAppNames).joined(separator: "\n")
    }
}

extension NSImage {
    func fittedThumbnail(maxSize: NSSize) -> NSImage {
        let source = size
        guard source.width > 0, source.height > 0 else { return self }
        let scale = min(maxSize.width / source.width, maxSize.height / source.height, 1)
        let target = NSSize(
            width: max(1, floor(source.width * scale)),
            height: max(1, floor(source.height * scale))
        )
        let sourceImage = self
        return NSImage(size: target, flipped: false) { rect in
            sourceImage.draw(
                in: rect,
                from: NSRect(origin: .zero, size: source),
                operation: .sourceOver,
                fraction: 1
            )
            return true
        }
    }
}

extension NSEvent.ModifierFlags {
    var carbonHotkeyBits: UInt32 {
        var bits: UInt32 = 0
        if contains(.control) { bits |= CarbonModifiers.control }
        if contains(.option) { bits |= CarbonModifiers.option }
        if contains(.shift) { bits |= CarbonModifiers.shift }
        if contains(.command) { bits |= CarbonModifiers.command }
        return bits
    }
}

enum HotkeyDisplay {
    static func string(keyCode: UInt16, flags: NSEvent.ModifierFlags, characters: String?) -> String {
        var text = ""
        if flags.contains(.control) { text += "⌃" }
        if flags.contains(.option) { text += "⌥" }
        if flags.contains(.shift) { text += "⇧" }
        if flags.contains(.command) { text += "⌘" }
        text += name(keyCode: keyCode, characters: characters)
        return text
    }

    private static func name(keyCode: UInt16, characters: String?) -> String {
        switch keyCode {
        case 49: return "Space"
        case 36, 76: return "Return"
        case 48: return "Tab"
        case 51: return "Delete"
        case 53: return "Esc"
        case 123: return "Left"
        case 124: return "Right"
        case 125: return "Down"
        case 126: return "Up"
        default:
            if let characters, let scalar = characters.unicodeScalars.first(where: { Character($0).isLetter || Character($0).isNumber }) {
                return String(Character(scalar)).uppercased()
            }
            return "Key \(keyCode)"
        }
    }
}
