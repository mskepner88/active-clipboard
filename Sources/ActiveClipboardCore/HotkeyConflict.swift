import Foundation

public struct HotkeyConflict: Equatable, Hashable {
    public var systemShortcut: String
    public var reason: String

    public init(systemShortcut: String, reason: String) {
        self.systemShortcut = systemShortcut
        self.reason = reason
    }
}

public enum HotkeyConflictChecker {
    public static func conflicts(for hotkey: HotkeyConfig) -> [HotkeyConflict] {
        var found: [HotkeyConflict] = []
        if hotkey.carbonModifiers == 0 {
            found.append(
                HotkeyConflict(
                    systemShortcut: "unmodified key",
                    reason: "A global hotkey needs at least one modifier so it does not swallow normal typing."
                )
            )
        }
        for known in knownShortcuts where known.keyCode == hotkey.keyCode && known.modifiers == hotkey.carbonModifiers {
            found.append(HotkeyConflict(systemShortcut: known.display, reason: known.reason))
        }
        return found
    }

    private struct KnownShortcut {
        var keyCode: UInt32
        var modifiers: UInt32
        var display: String
        var reason: String
    }

    private static let knownShortcuts: [KnownShortcut] = [
        KnownShortcut(
            keyCode: CarbonKeyCode.space,
            modifiers: CarbonModifiers.command,
            display: "⌘Space",
            reason: "Spotlight"
        ),
        KnownShortcut(
            keyCode: CarbonKeyCode.space,
            modifiers: CarbonModifiers.command | CarbonModifiers.option,
            display: "⌘⌥Space",
            reason: "Finder search window"
        ),
        KnownShortcut(
            keyCode: CarbonKeyCode.space,
            modifiers: CarbonModifiers.command | CarbonModifiers.control,
            display: "⌘⌃Space",
            reason: "Character Viewer"
        ),
        KnownShortcut(
            keyCode: CarbonKeyCode.space,
            modifiers: CarbonModifiers.control,
            display: "⌃Space",
            reason: "Select the previous input source"
        ),
        KnownShortcut(
            keyCode: CarbonKeyCode.ansiV,
            modifiers: CarbonModifiers.command | CarbonModifiers.shift,
            display: "⌘⇧V",
            reason: "Paste and Match Style in many apps"
        ),
    ]
}
