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
        .menuBarExtraStyle(.window)
    }
}

struct MenuContent: View {
    @ObservedObject var model: AppModel
    @State private var menuWindow: NSWindow?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            menuButton("Open Active Clipboard (\(model.settings.hotkey.display))") {
                model.showPanel()
            }
            Divider().padding(.vertical, 4)
            if model.clips.isEmpty {
                Text("Clipboard history is empty")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(model.clips.prefix(8))) { clip in
                            recentClipButton(clip)
                        }
                    }
                }
                .frame(maxHeight: 520)
            }
            Divider().padding(.vertical, 4)
            if model.showsCoffeeNudge {
                CoffeeNudgeCard(
                    onBuy: {
                        closeMenu()
                        model.openBuyMeACoffee()
                    },
                    onNotNow: {
                        closeMenu()
                        model.dismissCoffeeNudge()
                    }
                )
                .padding(.bottom, 4)
            }
            menuButton(Brand.buyMeACoffeeMenuTitle) {
                model.openBuyMeACoffee()
            }
            menuButton(Brand.alsoFromMenuTitle) {
                model.openAlsoFromSkeptacularApps()
            }
            Divider().padding(.vertical, 4)
            menuButton("Settings…") {
                model.showSettings()
            }
            menuButton("Quit Active Clipboard") {
                NSApp.terminate(nil)
            }
        }
        .padding(8)
        .frame(width: 360)
        .background(MenuWindowFinder { menuWindow = $0 })
    }

    private func recentClipButton(_ clip: Clip) -> some View {
        Button {
            closeMenu()
            model.paste(clip, transform: nil)
        } label: {
            HStack(alignment: .center, spacing: 10) {
                if let thumbnail = model.thumbnail(for: clip, fitting: NSSize(width: 200, height: 112)) {
                    Image(nsImage: thumbnail)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 168, height: 96)
                        .background(Color.black.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.15)))
                }
                Text(clip.menuTitle)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(MenuRowButtonStyle())
    }

    private func menuButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            closeMenu()
            action()
        } label: {
            Text(title)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(MenuRowButtonStyle())
    }

    private func closeMenu() {
        menuWindow?.orderOut(nil)
    }
}

private struct MenuRowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(configuration.isPressed ? Color.accentColor.opacity(0.45) : Color.clear)
            )
    }
}

private struct MenuWindowFinder: NSViewRepresentable {
    var onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        NSView(frame: .zero)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            if let window = nsView.window {
                onWindow(window)
            }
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
        model.noteFirstLaunchIfNeeded()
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
