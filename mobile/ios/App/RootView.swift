import SwiftUI
import UIKit
import ActiveClipboardCore
import ActiveClipboardSnippetsKit

struct RootView: View {
    @ObservedObject var model: LibraryModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var paste = ""
    @State private var sheet: ActiveSheet?

    var body: some View {
        TabView {
            NavigationStack {
                snippetList
                    .navigationTitle("Snippets")
            }
            .tabItem { Label("Snippets", systemImage: "text.quote") }

            NavigationStack {
                packList
                    .navigationTitle("Packs")
            }
            .tabItem { Label("Packs", systemImage: "square.stack") }

            NavigationStack {
                SettingsSupportView(model: model)
                    .navigationTitle("Settings")
            }
            .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(Color(red: 0.06, green: 0.43, blue: 0.42))
        .sheet(item: $sheet) { active in
            switch active {
            case .snippet(let snippet):
                SnippetEditor(model: model, existing: snippet, seedBody: nil)
            case .review(let text):
                SnippetEditor(model: model, existing: nil, seedBody: text)
            case .pack(let pack):
                PackEditor(model: model, existing: pack)
            }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                model.reload()
            }
        }
    }

    private var snippetList: some View {
        List {
            if model.library.nudgeIsEligible(now: Date()) {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(TipJarNudge.message)
                        HStack {
                            Button(TipJarNudge.buyButtonTitle) {
                                model.dismissNudge()
                                UIApplication.shared.open(Brand.buyMeACoffeeURL)
                            }
                            .buttonStyle(.borderedProminent)
                            Button(TipJarNudge.dismissButtonTitle) {
                                model.dismissNudge()
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section {
                TextField("Paste text here", text: $paste, axis: .vertical)
                    .lineLimit(3...6)
                if !paste.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Save this paste as a snippet? It stays on this iPhone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Save") { savePaste(paste) }
                    Button("Review") {
                        let text = paste
                        paste = ""
                        sheet = .review(text)
                    }
                }
                Button("Paste from clipboard") {
                    if let text = UIPasteboard.general.string {
                        paste = text
                    }
                }
            } header: {
                Text("Paste to save")
            }

            Section {
                ForEach(LibraryEditing.sortedSnippets(model.library.snippets)) { snippet in
                    Button {
                        sheet = .snippet(snippet)
                    } label: {
                        snippetRow(snippet)
                    }
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    sheet = .snippet(nil)
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
    }

    private var packList: some View {
        List {
            ForEach(LibraryEditing.sortedPacks(model.library.packs)) { pack in
                Button {
                    sheet = .pack(pack)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pack.title)
                        Text(pack.template.title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(SnippetPreview.packSubtitle(pack))
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .overlay {
            if model.library.packs.isEmpty {
                Text("A pack becomes one Markdown block in the keyboard.")
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    sheet = .pack(nil)
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
    }

    private func snippetRow(_ snippet: Snippet) -> some View {
        let flagged = model.library.isFlaggedSecret(snippet.id)
        return VStack(alignment: .leading, spacing: 2) {
            Text(snippet.title)
                .foregroundStyle(.primary)
            Text(SnippetPreview.subtitle(body: snippet.body, flaggedSecret: flagged))
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if flagged {
                Text("Secret")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.orange)
            }
        }
    }

    private func savePaste(_ text: String) {
        guard let draft = SnippetDrafting.fromPaste(text) else { return }
        model.saveSnippet(draft)
        paste = ""
    }
}

private enum ActiveSheet: Identifiable {
    case snippet(Snippet?)
    case review(String)
    case pack(ContextPack?)

    var id: String {
        switch self {
        case .snippet(let snippet):
            return "snippet-\(snippet?.id.uuidString ?? "new")"
        case .review(let text):
            return "review-\(text.hashValue)"
        case .pack(let pack):
            return "pack-\(pack?.id.uuidString ?? "new")"
        }
    }
}
