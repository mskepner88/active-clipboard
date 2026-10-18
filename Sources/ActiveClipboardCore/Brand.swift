import Foundation

/// Brand strings that should stay easy to retarget.
/// The display name is "Skeptacular Apps". Slugs and URLs use `skeptacularapps`.
public enum Brand {
    public static let displayName = "Skeptacular Apps"

    /// The only payment method. Change this one value to retarget the tip jar.
    public static let buyMeACoffeeURL = URL(string: "https://buymeacoffee.com/skeptacularapps")!

    /// Cross-promo. Change this one value to point somewhere else.
    public static let alsoFromURL = URL(string: "https://github.com/mskepner88/token-usage-monitor")!

    public static let buyMeACoffeeMenuTitle = "Buy me a coffee ($5)"
    public static let alsoFromMenuTitle = "Also from Skeptacular Apps"

    /// Matches `CFBundleIdentifier` in AppBundle/Info.plist. Not yet shipped.
    public static let bundleIdentifier = "com.skeptacularapps.ActiveClipboard"

    /// Future Homebrew tap. The cask template lives in packaging/active-clipboard.rb.
    public static let homebrewTap = "skeptacularapps/tap"
}
