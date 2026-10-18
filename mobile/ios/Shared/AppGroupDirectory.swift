import Foundation
import ActiveClipboardSnippetsKit

enum AppGroupDirectory {
    /// Nil when the App Group entitlement is not on this process. The keyboard does not fall back to a private folder, because that folder is not the app's.
    static func sharedURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: KeyboardPolicy.appGroupID)
    }

    /// Container app storage. Uses the App Group when the system provides it, otherwise the app's documents.
    static func appStorageURL() -> URL {
        sharedURL() ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
}
