import Foundation

/// Rules the iPhone keyboard is built around.
/// Allow Full Access is also the switch that lets a keyboard open network connections, so it stays off.
public enum KeyboardPolicy {
    public static let requestsOpenAccess = false
    public static let usesNetwork = false
    public static let appGroupID = "group.com.skeptacularapps.ActiveClipboard.Snippets"
    public static let bundleIdentifier = "com.skeptacularapps.ActiveClipboard.Snippets"
    public static let keyboardBundleIdentifier = "com.skeptacularapps.ActiveClipboard.Snippets.Keyboard"
    public static let libraryFileName = "library.json"
    public static let exchangeFormat = "active-clipboard-snippets"
    public static let exchangeVersion = 1
}
