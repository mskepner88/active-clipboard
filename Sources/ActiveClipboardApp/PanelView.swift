import ActiveClipboardCore
import AppKit
import SwiftUI

struct PanelView: View {
    @ObservedObject var model: AppModel
    @FocusState private var searchFocused: Bool

    private let chipKinds: [ClipKind] = [
        .url, .code, .json, .color, .markdown, .image, .file, .email, .sensitive, .plainText,
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.showsCoffeeNudge {
                CoffeeNudgeCard(
                    onBuy: { model.openBuyMeACoffee() },
                    onNotNow: { model.dismissCoffeeNudge() }
                )
                .padding(.horizontal, 12)
                .padding(.bottom, 8)
            }
            Divider()
            switch model.tab {
            case .history:
                history
            case .snippets:
                snippets
            case .packs:
                packs
            }
            Divider()
            footer
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { searchFocused = true }
        .onChange(of: model.panelGeneration) { _, _ in
            searchFocused = true
        }
        .onChange(of: model.search) { _, _ in
            model.keepSelectionVisible()
        }
        .onChange(of: model.kindFilter) { _, _ in
            model.keepSelectionVisible()
        }
        .sheet(isPresented: $model.showVariableSheet) {
            VariableFillView(model: model)
        }
        .sheet(item: $model.editor) { snippet in
            SnippetEditor(model: model, snippet: snippet)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "doc.on.clipboard")
                TextField("Search clips, snippets, and sources", text: $model.search)
                    .textFieldStyle(.roundedBorder)
                    .focused($searchFocused)
                Button {
                    model.showSettings()
                } label: {
                    Image(systemName: "gearshape")
                }
                .help("Settings")
            }
            Picker("Section", selection: $model.tab) {
                ForEach(PanelTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if model.tab == .history {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        chip(title: "All", selected: model.kindFilter == nil) {
                            model.kindFilter = nil
                        }
                        ForEach(chipKinds, id: \.self) { kind in
                            chip(title: kind.label, selected: model.kindFilter == kind) {
                                model.kindFilter = model.kindFilter == kind ? nil : kind
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
    }

    private var history: some View {
        VStack(spacing: 0) {
            if model.filteredClips.isEmpty {
                empty("Nothing in history matches this search.")
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 4) {
                        ForEach(model.filteredClips) { clip in
                            ClipRow(
                                clip: clip,
                                selected: clip.id == model.selectedClipID,
                                thumbnail: model.thumbnail(for: clip, fitting: NSSize(width: 240, height: 160))
                            )
                            .contentShape(Rectangle())
                            .onTapGesture {
                                model.selectedClipID = clip.id
                            }
                            .onTapGesture(count: 2) {
                                model.selectedClipID = clip.id
                                model.paste(clip, transform: nil)
                            }
                            .contextMenu {
                                Button("Paste") { model.paste(clip, transform: nil) }
                                Button(clip.pinned ? "Unpin" : "Pin") { model.togglePin(clip) }
                                Button("Promote to snippet") { model.promoteSelected() }
                                Button("Delete") { model.deleteClip(clip) }
                            }
                        }
                    }
                    .padding(8)
                }
            }
            historyActions
        }
    }

    private var historyActions: some View {
        HStack(spacing: 8) {
            Button("Paste") {
                if let clip = model.selectedClip {
                    model.paste(clip, transform: nil)
                }
            }
            Button(model.selectedClip?.pinned == true ? "Unpin" : "Pin") {
                if let clip = model.selectedClip {
                    model.togglePin(clip)
                }
            }
            .disabled(model.selectedClip == nil)
            Menu("Transform") {
                if let clip = model.selectedClip {
                    let text = clip.plainText ?? ""
                    ForEach(Transforms.offered(for: clip.classification, text: text)) { transform in
                        Button(transform.title) {
                            model.paste(clip, transform: transform)
                        }
                    }
                }
            }
            .disabled(model.selectedClip?.plainText == nil && model.selectedClip?.urlString == nil)
            Button("To snippet") {
                model.promoteSelected()
            }
            .disabled(model.selectedClip == nil)
            Spacer()
            Button(packButtonTitle) {
                if let clip = model.selectedClip {
                    model.togglePackSelection(clip)
                }
            }
            .disabled(model.selectedClip == nil)
        }
        .padding(10)
    }

    private var packButtonTitle: String {
        if let id = model.selectedClip?.id, model.packSelection.contains(id) {
            return "Remove from pack"
        }
        return "Add to pack"
    }

    private var snippets: some View {
        VStack(spacing: 0) {
            if !model.snippetErrors.isEmpty {
                Text(model.snippetErrors.joined(separator: "\n"))
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
            }
            if model.snippets.isEmpty {
                empty("No snippets yet. Promote a clip or create one.")
            } else {
                List(model.snippets, selection: snippetSelection) { snippet in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(snippet.title).font(.headline)
                        Text(snippet.notes.isEmpty ? snippet.body : snippet.notes)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    .tag(snippet.id)
                }
            }
            HStack {
                Button("New") { model.newSnippet() }
                Button("Edit") { model.editSelectedSnippet() }
                    .disabled(model.selectedSnippetID == nil)
                Button("Paste") {
                    if let snippet = model.snippets.first(where: { $0.id == model.selectedSnippetID }) {
                        model.beginPaste(snippet)
                    }
                }
                .disabled(model.selectedSnippetID == nil)
                Spacer()
                Button("Delete") {
                    if let snippet = model.snippets.first(where: { $0.id == model.selectedSnippetID }) {
                        model.deleteSnippet(snippet)
                    }
                }
                .disabled(model.selectedSnippetID == nil)
            }
            .padding(10)
        }
    }

    private var packs: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Clips in this pack")
                    .font(.headline)
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Array(model.clips.prefix(40))) { clip in
                            Toggle(isOn: Binding(
                                get: { model.packSelection.contains(clip.id) },
                                set: { _ in model.togglePackSelection(clip) }
                            )) {
                                Text(clip.menuTitle).lineLimit(1)
                            }
                            if model.packTemplate == .handoffTaskRecord, model.packSelection.contains(clip.id) {
                                Picker("Section", selection: Binding(
                                    get: { model.packSections[clip.id] ?? .sources },
                                    set: { model.packSections[clip.id] = $0 }
                                )) {
                                    ForEach(HandoffSection.allCases, id: \.self) { section in
                                        Text(section.heading).tag(section)
                                    }
                                }
                                .labelsHidden()
                            }
                        }
                    }
                }
                if !model.packs.isEmpty {
                    Divider()
                    Text("Saved")
                        .font(.headline)
                    ForEach(model.packs) { pack in
                        HStack {
                            Button(pack.title) { model.pasteSavedPack(pack) }
                            Spacer()
                            Button {
                                model.deletePack(pack)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
            .padding(12)
            .frame(width: 230)

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                TextField("Pack title", text: $model.packTitle)
                    .textFieldStyle(.roundedBorder)
                Picker("Template", selection: $model.packTemplate) {
                    ForEach(PackTemplate.allCases, id: \.self) { template in
                        Text(template.title).tag(template)
                    }
                }
                ScrollView {
                    Text(preview)
                        .font(.system(.body, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                HStack {
                    Button("Paste pack") { model.pasteCurrentPack() }
                    Button("Save pack") { model.saveCurrentPack() }
                    Spacer()
                    Text("\(model.packSelection.count) selected")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(12)
        }
    }

    private var preview: String {
        let pack = model.currentPack()
        if pack.items.count < 2 {
            return "Select at least two clips. Plain bundle joins them with sources and times. Handoff / Task Record fills Requester, Desired outcome, Sources, Acceptance criteria, Boundaries, Blocker rule, and Receipts."
        }
        return PackRenderer.render(pack, options: PackRenderOptions(timeZone: .current))
    }

    private var footer: some View {
        HStack {
            Text(model.statusMessage ?? "↑↓ select  ·  return pastes  ·  esc closes")
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer()
            Text(model.settings.hotkey.display)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func empty(_ message: String) -> some View {
        VStack {
            Spacer()
            Text(message)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding()
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var snippetSelection: Binding<Set<UUID>> {
        Binding(
            get: { model.selectedSnippetID.map { [$0] } ?? [] },
            set: { model.selectedSnippetID = $0.first }
        )
    }

    private func chip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(selected ? Color.accentColor.opacity(0.85) : Color(nsColor: .controlBackgroundColor), in: Capsule())
                .foregroundStyle(selected ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

struct ClipRow: View {
    var clip: Clip
    var selected: Bool
    var thumbnail: NSImage?

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            leading
            VStack(alignment: .leading, spacing: 3) {
                Text(clip.maskedPreview(maxCharacters: 180))
                    .font(monospaced ? .system(.body, design: .monospaced) : .body)
                    .lineLimit(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 6) {
                    Text(clip.classification.primary.label)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(badge.opacity(0.18), in: Capsule())
                        .foregroundStyle(badge)
                    if let language = clip.classification.language {
                        Text(language)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if clip.pinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if clip.classification.isSensitive {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(.red)
                    }
                    Text(clip.sourceAppName ?? "Unknown app")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(relative(clip.updatedAt))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(8)
        .background(selected ? Color.accentColor.opacity(0.18) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private var leading: some View {
        if let hex = clip.classification.colorHex, let color = Color(clipboardHex: hex) {
            Circle().fill(color).frame(width: 16, height: 16).padding(.top, 2)
        } else if let thumbnail {
            Image(nsImage: thumbnail)
                .resizable()
                .scaledToFit()
                .frame(width: 120, height: 80)
                .background(Color.black.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.12)))
        }
    }

    private var monospaced: Bool {
        switch clip.classification.primary {
        case .code, .json: return true
        default: return false
        }
    }

    private var badge: Color {
        switch clip.classification.primary {
        case .url: return .blue
        case .code, .json: return .purple
        case .sensitive: return .red
        case .color: return .orange
        case .image, .file, .filePath: return .teal
        case .email, .phone: return .indigo
        case .markdown: return .brown
        default: return .secondary
        }
    }

    private func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct VariableFillView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(model.pendingSnippet?.title ?? "Fill variables")
                .font(.title3.weight(.semibold))
            Text("Built-ins {{clipboard}}, {{date}}, and {{selection}} fill themselves. {{selection}} is empty in this build.")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(model.variableDraft.keys.sorted(), id: \.self) { name in
                TextField(name, text: binding(name))
                    .textFieldStyle(.roundedBorder)
            }
            HStack {
                Spacer()
                Button("Cancel") { model.showVariableSheet = false }
                Button("Paste") { model.submitVariableSheet() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func binding(_ name: String) -> Binding<String> {
        Binding(
            get: { model.variableDraft[name] ?? "" },
            set: { model.variableDraft[name] = $0 }
        )
    }
}

struct SnippetEditor: View {
    @ObservedObject var model: AppModel
    var snippet: Snippet
    @State private var title: String
    @State private var notes: String
    @State private var tags: String
    @State private var bodyText: String

    init(model: AppModel, snippet: Snippet) {
        self.model = model
        self.snippet = snippet
        _title = State(initialValue: snippet.title)
        _notes = State(initialValue: snippet.notes)
        _tags = State(initialValue: snippet.tags.joined(separator: ", "))
        _bodyText = State(initialValue: snippet.body)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Snippet").font(.title3.weight(.semibold))
            TextField("Title", text: $title).textFieldStyle(.roundedBorder)
            TextField("Notes — when to use this", text: $notes).textFieldStyle(.roundedBorder)
            TextField("Tags, comma separated", text: $tags).textFieldStyle(.roundedBorder)
            TextEditor(text: $bodyText)
                .font(.system(.body, design: .monospaced))
                .frame(minHeight: 220)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
            Text("Stored as Markdown with front matter in the snippets folder. Use {{variables}}.")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Cancel") { model.editor = nil }
                Button("Save") {
                    model.saveEditor(title: title, notes: notes, tags: tags, body: bodyText)
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 520, height: 480)
    }
}

extension Color {
    init?(clipboardHex hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") {
            value.removeFirst()
        }
        guard value.count == 6 || value.count == 8, let number = UInt64(value, radix: 16) else {
            return nil
        }
        let red: Double
        let green: Double
        let blue: Double
        if value.count == 8 {
            red = Double((number >> 24) & 0xff) / 255
            green = Double((number >> 16) & 0xff) / 255
            blue = Double((number >> 8) & 0xff) / 255
        } else {
            red = Double((number >> 16) & 0xff) / 255
            green = Double((number >> 8) & 0xff) / 255
            blue = Double(number & 0xff) / 255
        }
        self.init(red: red, green: green, blue: blue)
    }
}
