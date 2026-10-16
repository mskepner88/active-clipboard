import ActiveClipboardCore
import AppKit
import SwiftUI

@main
struct ActiveClipboardMain: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Active Clipboard", systemImage: "doc.on.clipboard") {
            MenuContent(model: appDelegate.model)
        }
        .menuBarExtraStyle(.menu)
    }
}

struct MenuContent: View {
    @ObservedObject var model: AppModel

    var body: some View {
        Button("Open Active Clipboard (\(model.settings.hotkey.display))") {
            model.showPanel()
        }
        Divider()
        if model.clips.isEmpty {
            Text("Clipboard history is empty")
        } else {
            ForEach(Array(model.clips.prefix(8))) { clip in
                Button(clip.menuTitle) {
                    model.paste(clip, transform: nil)
                }
            }
        }
        Divider()
        Button("Settings…") {
            model.showSettings()
        }
        Button("Quit Active Clipboard") {
            NSApp.terminate(nil)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model: AppModel
    private let hotkeys = HotkeyController()
    private let pasteboard = PasteboardWatcher()
    private let pasteBack = PasteBackController()
    private var panel: HistoryPanelController?
    private var settings: SettingsWindowController?
    private var hud: HUDController?

    override init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let preferred = SupportPaths.defaultRoot(home: home)
        let store: AppStore
        if let created = try? AppStore(root: preferred) {
            store = created
        } else {
            let fallback = FileManager.default.temporaryDirectory.appendingPathComponent("ActiveClipboard", isDirectory: true)
            guard let created = try? AppStore(root: fallback) else {
                fatalError("Active Clipboard could not create a storage directory.")
            }
            store = created
        }
        model = AppModel(store: store)
        super.init()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        try? model.store.seedSampleSnippetIfEmpty()
        model.reload()
        hud = HUDController()
        panel = HistoryPanelController(model: model)
        settings = SettingsWindowController(model: model)
        wire()
        hotkeys.onPress = { [weak self] in
            self?.model.togglePanel()
        }
        let registered = hotkeys.register(model.settings.hotkey)
        if !registered {
            model.statusMessage = "The global hotkey could not be registered."
        }
        pasteboard.onChange = { [weak self] draft in
            self?.model.ingest(draft)
        }
        pasteboard.start()
        model.refreshHotkeyWarning()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    private func wire() {
        model.onShowPanel = { [weak self] in
            self?.capturePreviousApp()
            self?.panel?.show()
        }
        model.onTogglePanel = { [weak self] in
            guard let self else { return }
            if self.panel?.window.isVisible == true {
                self.panel?.hide()
            } else {
                self.capturePreviousApp()
                self.panel?.show()
            }
        }
        model.onHidePanel = { [weak self] in
            self?.panel?.hide()
        }
        model.onShowSettings = { [weak self] in
            self?.settings?.show()
        }
        model.onHUD = { [weak self] message in
            self?.hud?.show(message)
        }
        model.onRegisterHotkey = { [weak self] config in
            guard let self else { return }
            if !self.hotkeys.register(config) {
                self.model.statusMessage = "The global hotkey could not be registered."
            }
        }
        model.onPaste = { [weak self] payload in
            guard let self else { return }
            self.pasteBack.paste(
                payload,
                restore: self.model.settings.restoreClipboardAfterPaste,
                previous: self.model.previousApp,
                watcher: self.pasteboard,
                hud: { [weak self] message in
                    self?.hud?.show(message)
                }
            )
        }
        model.onLaunchAtLogin = { enabled in
            LoginItemController.setEnabled(enabled)
        }
        settings?.onHotkeyEvent = { [weak self] event in
            self?.model.captureHotkey(event)
        }
    }

    private func capturePreviousApp() {
        let front = NSWorkspace.shared.frontmostApplication
        if front?.processIdentifier != NSRunningApplication.current.processIdentifier {
            model.previousApp = front
        }
    }
}
