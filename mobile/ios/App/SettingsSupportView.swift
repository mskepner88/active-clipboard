import SwiftUI
import UIKit
import ActiveClipboardCore
import ActiveClipboardSnippetsKit

struct SettingsSupportView: View {
    @ObservedObject var model: LibraryModel
    @State private var exporting = false
    @State private var importing = false
    @State private var exportDocument = ExchangeDocument(data: Data())

    var body: some View {
        Form {
            Section("Keyboard") {
                Text("Add Active Clipboard in Settings → General → Keyboard → Keyboards. Leave Allow Full Access off. This keyboard has no network access and inserts snippets you save here.")
            }
            Section("Move snippets") {
                Text("Export a JSON file to take snippets to the Mac app. The file includes the Markdown each snippet would have in the Mac snippet folder. Import that JSON, or a Mac .md snippet, back onto this iPhone.")
                Button("Export JSON") {
                    if let data = model.exportData() {
                        exportDocument = ExchangeDocument(data: data)
                        exporting = true
                    }
                }
                Button("Import") { importing = true }
                if let message = model.message {
                    Text(message)
                    Button("Dismiss") { model.message = nil }
                }
            }
            Section(Brand.displayName) {
                Button(Brand.buyMeACoffeeMenuTitle) {
                    UIApplication.shared.open(Brand.buyMeACoffeeURL)
                }
                Button("\(Brand.alsoFromMenuTitle): Token Usage Monitor") {
                    UIApplication.shared.open(Brand.alsoFromURL)
                }
                Text("Active Clipboard is free. Buy Me a Coffee opens in your browser. Nothing you type is uploaded.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .fileExporter(
            isPresented: $exporting,
            document: exportDocument,
            contentType: .json,
            defaultFilename: "active-clipboard-snippets"
        ) { _ in }
        .fileImporter(
            isPresented: $importing,
            allowedContentTypes: [.json, .plainText, .utf8PlainText]
        ) { result in
            switch result {
            case .success(let url):
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    model.importData(data)
                } else {
                    model.message = "Could not read that file."
                }
            case .failure:
                model.message = "Could not import that file."
            }
        }
    }
}
