import SwiftUI
import ActiveClipboardCore
import ActiveClipboardSnippetsKit

struct SnippetEditor: View {
    @ObservedObject var model: LibraryModel
    var existing: Snippet?
    var seedBody: String?
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var bodyText = ""
    @State private var tags = ""
    @State private var notes = ""
    @State private var userFlag = false

    private var detected: Bool {
        !PrivacyFilter.detectSecrets(in: bodyText).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                TextField("Body", text: $bodyText, axis: .vertical)
                    .lineLimit(5...12)
                    .font(.body.monospaced())
                TextField("Tags, comma separated", text: $tags)
                TextField("Notes", text: $notes, axis: .vertical)
                    .lineLimit(2...4)
                Toggle(isOn: Binding(
                    get: { userFlag || detected },
                    set: { userFlag = $0 }
                )) {
                    Text(detected ? "Detected token. The keyboard always masks this." : "Treat as secret")
                }
                .disabled(detected)
                LabeledContent("Keyboard preview") {
                    Text(SnippetPreview.subtitle(body: bodyText, flaggedSecret: userFlag || detected))
                        .font(.body.monospaced())
                }
            }
            .navigationTitle(existing == nil ? "New snippet" : "Edit snippet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                }
                if existing != nil {
                    ToolbarItem(placement: .bottomBar) {
                        Button("Delete", role: .destructive) {
                            if let existing {
                                model.deleteSnippet(id: existing.id)
                            }
                            dismiss()
                        }
                    }
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        if let existing {
            title = existing.title
            bodyText = existing.body
            tags = existing.tags.joined(separator: ", ")
            notes = existing.notes
            userFlag = model.library.isFlaggedSecret(existing.id)
        } else if let seedBody {
            bodyText = seedBody
            userFlag = !PrivacyFilter.detectSecrets(in: seedBody).isEmpty
        }
    }

    private func save() {
        let draft: PastedSnippetDraft
        if let existing {
            draft = SnippetDrafting.edited(
                existing: existing,
                title: title,
                body: bodyText,
                tags: SnippetDrafting.parseTags(tags),
                notes: notes,
                userFlag: userFlag,
                now: Date()
            )
        } else {
            draft = SnippetDrafting.make(
                title: title,
                body: bodyText,
                tags: SnippetDrafting.parseTags(tags),
                notes: notes,
                userFlag: userFlag,
                now: Date()
            )
        }
        model.saveSnippet(draft)
        dismiss()
    }
}
