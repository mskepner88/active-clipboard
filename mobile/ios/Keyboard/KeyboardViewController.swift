import UIKit
import SwiftUI
import ActiveClipboardSnippetsKit

final class KeyboardViewController: UIInputViewController {
    private let bridge = KeyboardBridge()
    private var host: UIHostingController<KeyboardRootView>?

    override func viewDidLoad() {
        super.viewDidLoad()
        bridge.controller = self
        bridge.reload()
        let host = UIHostingController(rootView: KeyboardRootView(bridge: bridge))
        self.host = host
        addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        host.view.backgroundColor = .clear
        view.addSubview(host.view)
        let height = view.heightAnchor.constraint(equalToConstant: 300)
        height.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            host.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            host.view.topAnchor.constraint(equalTo: view.topAnchor),
            host.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            height,
        ])
        host.didMove(toParent: self)
        view.backgroundColor = .secondarySystemBackground
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        bridge.reload()
    }

    func insertSnippetText(_ text: String) {
        textDocumentProxy.insertText(text)
        bridge.noteInserted()
    }

    func deleteBackward() {
        textDocumentProxy.deleteBackward()
    }

    func advanceKeyboard() {
        advanceToNextInputMode()
    }
}

enum KeyboardMode: Equatable {
    case browse
    case fill(UUID)
    case confirm(String)
}

final class KeyboardBridge: ObservableObject {
    weak var controller: KeyboardViewController?
    @Published var library = StoredLibrary()
    @Published var query = ""
    @Published var showsPacks = false
    @Published var shared = false
    @Published var mode: KeyboardMode = .browse
    @Published var values: [String: String] = [:]
    private var fileURL: URL?

    func reload() {
        if let directory = AppGroupDirectory.sharedURL() {
            shared = true
            let url = LibraryStore.fileURL(in: directory)
            fileURL = url
            if FileManager.default.fileExists(atPath: url.path) {
                library = LibraryStore.load(from: url)
            } else {
                library = StoredLibrary(snippets: [LibrarySeed.sample()])
            }
        } else {
            shared = false
            fileURL = nil
            library = StoredLibrary(snippets: [LibrarySeed.sample()])
        }
    }

    func noteInserted() {
        guard let fileURL, FileManager.default.fileExists(atPath: fileURL.path) else { return }
        var stored = LibraryStore.load(from: fileURL)
        stored.recordInsert()
        try? LibraryStore.save(stored, to: fileURL)
    }

    func requestInsert(_ text: String, masked: Bool) {
        if masked {
            mode = .confirm(text)
        } else {
            controller?.insertSnippetText(text)
            mode = .browse
        }
    }

    func confirmInsert() {
        guard case .confirm(let text) = mode else { return }
        controller?.insertSnippetText(text)
        mode = .browse
    }
}
