import ActiveClipboardCore
import AppKit
import ApplicationServices
import Carbon
import CoreGraphics
import ServiceManagement
import SwiftUI

// MARK: - Hotkey

final class HotkeyController {
    var onPress: (() -> Void)?
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?

    @discardableResult
    func register(_ config: HotkeyConfig) -> Bool {
        unregister()
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(
            GetApplicationEventTarget(),
            carbonHotkeyCallback,
            1,
            &spec,
            userData,
            &handler
        )
        guard installed == noErr else { return false }
        let hotKeyID = EventHotKeyID(signature: OSType(0x4143_4C50), id: 1)
        let status = RegisterEventHotKey(
            config.keyCode,
            config.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKey
        )
        if status != noErr {
            unregister()
            return false
        }
        return true
    }

    func unregister() {
        if let hotKey {
            UnregisterEventHotKey(hotKey)
            self.hotKey = nil
        }
        if let handler {
            RemoveEventHandler(handler)
            self.handler = nil
        }
    }

    fileprivate func fire() {
        DispatchQueue.main.async { [weak self] in
            self?.onPress?()
        }
    }

    deinit {
        unregister()
    }
}

private func carbonHotkeyCallback(
    _ next: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let userData else { return noErr }
    let controller = Unmanaged<HotkeyController>.fromOpaque(userData).takeUnretainedValue()
    controller.fire()
    return noErr
}

// MARK: - Pasteboard

final class PasteboardWatcher: @unchecked Sendable {
    var onChange: ((ClipDraft) -> Void)?
    private var timer: Timer?
    private var lastChangeCount: Int = -1

    func start() {
        lastChangeCount = NSPasteboard.general.changeCount
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { [weak self] _ in
            self?.poll()
        }
    }

    func noteChangeCount(_ count: Int) {
        lastChangeCount = count
    }

    private func poll() {
        let pasteboard = NSPasteboard.general
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        onChange?(PasteboardReader.snapshot(pasteboard))
    }
}

enum PasteboardReader {
    static func snapshot(_ pasteboard: NSPasteboard) -> ClipDraft {
        let types = (pasteboard.types ?? []).map(\.rawValue)
        var plain = pasteboard.string(forType: .string)
        if plain == nil, let rtf = pasteboard.data(forType: .rtf),
           let attributed = NSAttributedString(rtf: rtf, documentAttributes: nil) {
            plain = attributed.string
        }
        let html = pasteboard.string(forType: .html)
        var urlString = pasteboard.string(forType: .URL)
        var filePaths: [String] = []
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] {
            filePaths = urls.filter(\.isFileURL).map(\.path)
            if urlString == nil, let web = urls.first(where: { !$0.isFileURL }) {
                urlString = web.absoluteString
            }
        }
        var imageData = pasteboard.data(forType: .png)
        if imageData == nil, let tiff = pasteboard.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            imageData = png
        }
        if (plain == nil || plain?.isEmpty == true), let urlString, filePaths.isEmpty, imageData == nil {
            plain = urlString
        }

        var sourceName: String?
        var sourceBundle: String?
        let front = NSWorkspace.shared.frontmostApplication
        if front?.processIdentifier != NSRunningApplication.current.processIdentifier {
            sourceName = front?.localizedName
            sourceBundle = front?.bundleIdentifier
        }
        if let marked = pasteboard.string(forType: NSPasteboard.PasteboardType("org.nspasteboard.source")), !marked.isEmpty {
            sourceBundle = sourceBundle ?? marked
        }

        return ClipDraft(
            plainText: plain,
            html: html,
            urlString: urlString,
            imageData: imageData,
            filePaths: filePaths,
            pasteboardTypes: types,
            sourceAppName: sourceName,
            sourceBundleID: sourceBundle
        )
    }
}

// MARK: - Paste-back

struct ClipboardBackup {
    var items: [[NSPasteboard.PasteboardType: Data]]

    static func capture(from pasteboard: NSPasteboard) -> ClipboardBackup {
        var items: [[NSPasteboard.PasteboardType: Data]] = []
        for item in pasteboard.pasteboardItems ?? [] {
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type] = data
                }
            }
            if !dict.isEmpty {
                items.append(dict)
            }
        }
        return ClipboardBackup(items: items)
    }

    func restore(to pasteboard: NSPasteboard) {
        guard !items.isEmpty else { return }
        pasteboard.clearContents()
        let objects: [NSPasteboardItem] = items.map { dict in
            let item = NSPasteboardItem()
            for (type, data) in dict {
                item.setData(data, forType: type)
            }
            return item
        }
        pasteboard.writeObjects(objects)
    }
}

enum AccessibilityAuth {
    static func isTrusted(prompt: Bool) -> Bool {
        if !prompt {
            return AXIsProcessTrusted()
        }
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }
}

enum ModifierWait {
    private static let codes: [CGKeyCode] = [56, 60, 59, 62, 58, 61, 55, 54, 63]

    static func isAnyDown() -> Bool {
        codes.contains { CGEventSource.keyState(.hidSystemState, key: $0) }
    }

    static func waitUntilReleased(timeout: TimeInterval = 2.5) async {
        let start = Date()
        while isAnyDown() {
            if Date().timeIntervalSince(start) > timeout {
                break
            }
            try? await Task.sleep(nanoseconds: 30_000_000)
        }
        try? await Task.sleep(nanoseconds: 40_000_000)
    }
}

enum KeySynth {
    static func commandV() {
        let source = CGEventSource(stateID: .hidSystemState)
        let keyCode: CGKeyCode = CGKeyCode(CarbonKeyCode.ansiV)
        let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        down?.flags = .maskCommand
        let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}

final class PasteBackController {
    func paste(
        _ payload: PastePayload,
        restore: Bool,
        previous: NSRunningApplication?,
        watcher: PasteboardWatcher,
        hud: @escaping (String) -> Void
    ) {
        let pasteboard = NSPasteboard.general
        let backup = ClipboardBackup.capture(from: pasteboard)
        write(payload, to: pasteboard)
        watcher.noteChangeCount(pasteboard.changeCount)
        hud("Copied")

        Task {
            await ModifierWait.waitUntilReleased()
            let trusted = AccessibilityAuth.isTrusted(prompt: false)
            DispatchQueue.main.async {
                guard let previous, previous.processIdentifier != NSRunningApplication.current.processIdentifier else {
                    hud("Copied — press ⌘V")
                    return
                }
                previous.activate()
                guard trusted else {
                    hud("Copied — press ⌘V")
                    return
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    KeySynth.commandV()
                    hud("Pasted")
                    guard restore else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                        backup.restore(to: NSPasteboard.general)
                        watcher.noteChangeCount(NSPasteboard.general.changeCount)
                    }
                }
            }
        }
    }

    private func write(_ payload: PastePayload, to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        switch payload {
        case .text(let text):
            pasteboard.setString(text, forType: .string)
        case .image(let data):
            pasteboard.setData(data, forType: .png)
        case .files(let paths):
            let urls = paths.map { URL(fileURLWithPath: $0) as NSURL }
            pasteboard.writeObjects(urls)
        }
    }
}

enum LoginItemController {
    static func setEnabled(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return nil
        } catch {
            return "Launch at login needs the bundled ActiveClipboard.app. \(error.localizedDescription)"
        }
    }
}

// MARK: - Windows

final class HistoryPanelController {
    let window: NSPanel
    private var monitor: Any?
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
        let hosting = NSHostingController(rootView: PanelView(model: model))
        window = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 680),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Active Clipboard"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.contentViewController = hosting
        window.minSize = NSSize(width: 420, height: 480)
        window.center()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.window === self.window else { return event }
            return self.handle(event)
        }
    }

    func show() {
        positionOnMouseScreen()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        model.panelGeneration += 1
    }

    func hide() {
        window.orderOut(nil)
    }

    private func handle(_ event: NSEvent) -> NSEvent? {
        switch event.keyCode {
        case 53:
            hide()
            return nil
        case 36, 76:
            model.confirmKey()
            return nil
        case 125:
            model.moveSelection(1)
            return nil
        case 126:
            model.moveSelection(-1)
            return nil
        default:
            return event
        }
    }

    private func positionOnMouseScreen() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let screen else { return }
        let visible = screen.visibleFrame
        var frame = window.frame
        frame.size.width = min(max(frame.width, 480), visible.width - 40)
        frame.size.height = min(max(frame.height, 560), visible.height - 40)
        frame.origin.x = visible.midX - frame.width / 2
        frame.origin.y = visible.midY - frame.height / 2
        window.setFrame(frame, display: false)
    }
}

final class SettingsWindowController {
    let window: NSWindow
    var onHotkeyEvent: ((NSEvent) -> Void)?
    private var monitor: Any?
    private let model: AppModel

    init(model: AppModel) {
        self.model = model
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Active Clipboard Settings"
        let hosting = NSHostingController(rootView: SettingsView(model: model))
        // SwiftUI's grouped form reports a tiny ideal size. If the hosting
        // controller is allowed to resize the window to that, Settings opens
        // as a title-bar sliver.
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: 580, height: 720))
        window.minSize = NSSize(width: 480, height: 560)
        window.isReleasedWhenClosed = false
        window.center()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.model.isRecordingHotkey, event.window === self.window else { return event }
            self.onHotkeyEvent?(event)
            return nil
        }
    }

    func show() {
        if window.frame.height < 500 || window.frame.width < 420 {
            window.setContentSize(NSSize(width: 580, height: 720))
            window.center()
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }
}

final class HUDController {
    private let panel: NSPanel
    private var timer: Timer?

    init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 48),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
    }

    func show(_ message: String) {
        let host = NSHostingView(rootView: HUDView(message: message))
        panel.contentView = host
        let width: CGFloat = max(220, min(420, CGFloat(message.count) * 9 + 48))
        let height: CGFloat = 48
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        if let screen {
            let visible = screen.visibleFrame
            panel.setFrame(
                NSRect(x: visible.midX - width / 2, y: visible.maxY - 96, width: width, height: height),
                display: true
            )
        }
        panel.orderFrontRegardless()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.6, repeats: false) { [weak self] _ in
            self?.panel.orderOut(nil)
        }
    }
}

struct HUDView: View {
    var message: String

    var body: some View {
        Text(message)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.ultraThinMaterial, in: Capsule())
    }
}
