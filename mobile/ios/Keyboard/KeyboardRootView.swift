import SwiftUI
import ActiveClipboardCore
import ActiveClipboardSnippetsKit

struct KeyboardRootView: View {
    @ObservedObject var bridge: KeyboardBridge

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            content
            HStack {
                Button("Delete") { bridge.controller?.deleteBackward() }
                Spacer()
                Button("Next keyboard") { bridge.controller?.advanceKeyboard() }
            }
            .font(.subheadline)
        }
        .padding(10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack {
            Button(bridge.showsPacks ? "Snippets" : "Snippets") { bridge.showsPacks = false }
                .fontWeight(bridge.showsPacks ? .regular : .semibold)
            Button("Packs") { bridge.showsPacks = true }
                .fontWeight(bridge.showsPacks ? .semibold : .regular)
            Spacer()
            Text(bridge.shared ? "On this iPhone" : "Open the app to share snippets")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch bridge.mode {
        case .confirm:
            VStack(alignment: .leading, spacing: 8) {
                Text("Insert this secret? It stays hidden here.")
                    .font(.subheadline)
                HStack {
                    Button("Insert") { bridge.confirmInsert() }
                        .buttonStyle(.borderedProminent)
                    Button("Cancel") { bridge.mode = .browse }
                }
            }
        case .fill(let id):
            if let snippet = bridge.library.snippets.first(where: { $0.id == id }) {
                fillIn(snippet)
            } else {
                browse
            }
        case .browse:
            browse
        }
    }

    private var browse: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Search", text: $bridge.query)
                .textFieldStyle(.roundedBorder)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if bridge.showsPacks {
                        let packs = LibraryEditing.matchingPacks(bridge.library, query: bridge.query)
                        if packs.isEmpty {
                            Text("No context packs yet.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(packs) { pack in
                            Button {
                                insert(pack)
                            } label: {
                                row(title: pack.title, subtitle: SnippetPreview.packSubtitle(pack))
                            }
                        }
                    } else {
                        let snippets = LibraryEditing.matchingSnippets(bridge.library, query: bridge.query)
                        if snippets.isEmpty {
                            Text("No snippets yet. Add them in Active Clipboard.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(snippets) { snippet in
                            Button {
                                insert(snippet)
                            } label: {
                                row(
                                    title: snippet.title,
                                    subtitle: SnippetPreview.subtitle(
                                        body: snippet.body,
                                        flaggedSecret: bridge.library.isFlaggedSecret(snippet.id)
                                    )
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    private func fillIn(_ snippet: Snippet) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(snippet.title).font(.headline)
            ForEach(KeyboardInsertion.userVariableNames(snippet), id: \.self) { name in
                TextField(name, text: binding(for: name))
                    .textFieldStyle(.roundedBorder)
            }
            HStack {
                Button("Insert") {
                    let context = KeyboardInsertion.context(
                        values: bridge.values,
                        now: Date(),
                        timeZone: .current
                    )
                    let text = KeyboardInsertion.snippetText(snippet, context: context)
                    bridge.requestInsert(
                        text,
                        masked: SnippetPreview.showsMask(body: snippet.body, flaggedSecret: bridge.library.isFlaggedSecret(snippet.id))
                    )
                }
                .buttonStyle(.borderedProminent)
                Button("Back") { bridge.mode = .browse }
            }
        }
    }

    private func row(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            Text(subtitle)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private func insert(_ snippet: Snippet) {
        if KeyboardInsertion.needsFillIn(snippet) {
            bridge.values = [:]
            bridge.mode = .fill(snippet.id)
            return
        }
        let context = KeyboardInsertion.context(values: [:], now: Date(), timeZone: .current)
        let text = KeyboardInsertion.snippetText(snippet, context: context)
        bridge.requestInsert(
            text,
            masked: SnippetPreview.showsMask(body: snippet.body, flaggedSecret: bridge.library.isFlaggedSecret(snippet.id))
        )
    }

    private func insert(_ pack: ContextPack) {
        let text = KeyboardInsertion.packText(pack, timeZone: .current)
        bridge.requestInsert(text, masked: SnippetPreview.packShowsMask(pack))
    }

    private func binding(for name: String) -> Binding<String> {
        Binding(
            get: { bridge.values[name] ?? "" },
            set: { bridge.values[name] = $0 }
        )
    }
}
