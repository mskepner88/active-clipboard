import AppKit

enum ExternalLinks {
    /// Hands the URL to macOS so the default browser opens it. This does not use URLSession.
    static func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }
}
