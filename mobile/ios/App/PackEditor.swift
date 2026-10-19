import SwiftUI
import ActiveClipboardCore
import ActiveClipboardSnippetsKit

struct PackEditor: View {
    @ObservedObject var model: LibraryModel
    var existing: ContextPack?
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var template: PackTemplate = .plainBundle
    @State private var notes = ""
    @State private var items: [PackItem] = []

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                Picker("Template", selection: $template) {
                    ForEach(PackTemplate.allCases, id: \.self) { value in
                        Text(value.title).tag(value)
                    }
                }
                TextField("Notes", text: $notes, axis: .vertical)
                    .lineLimit(2...4)
                Section("Items") {
                    ForEach($items) { $item in
                        TextField("Item title", text: $item.title)
                        TextField("Item body", text: $item.body, axis: .vertical)
                            .lineLimit(2...6)
                        if template == .handoffTaskRecord {
                            Picker("Section", selection: sectionBinding(for: item.id)) {
                                ForEach(HandoffSection.allCases, id: \.self) { section in
                                    Text(section.heading).tag(Optional(section))
                                }
                            }
                        }
                        Button("Remove item", role: .destructive) {
                            items.removeAll { $0.id == item.id }
                        }
                    }
                    Button("Add item") {
                        items.append(PackItem(title: "", body: "", section: template == .handoffTaskRecord ? .outcome : nil))
                    }
                }
            }
            .navigationTitle(existing == nil ? "New pack" : "Edit pack")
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
                            if let existing { model.deletePack(id: existing.id) }
                            dismiss()
                        }
                    }
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard items.isEmpty else { return }
        if let existing {
            title = existing.title
            template = existing.template
            notes = existing.notes
            items = existing.items
        } else {
            items = [PackItem(title: "", body: "")]
        }
    }

    private func save() {
        let now = Date()
        let pack = ContextPack(
            id: existing?.id ?? UUID(),
            title: title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Pack" : title.trimmingCharacters(in: .whitespacesAndNewlines),
            template: template,
            items: items.filter { !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !$0.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
            notes: notes,
            createdAt: existing?.createdAt ?? now,
            updatedAt: now
        )
        model.savePack(pack)
        dismiss()
    }

    private func sectionBinding(for id: UUID) -> Binding<HandoffSection?> {
        Binding(
            get: { items.first { $0.id == id }?.section },
            set: { newValue in
                guard let index = items.firstIndex(where: { $0.id == id }) else { return }
                items[index].section = newValue
            }
        )
    }
}
