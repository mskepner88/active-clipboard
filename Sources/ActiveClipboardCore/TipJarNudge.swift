import Foundation

/// Local, one-time coffee nudge. No network. Eligibility is pure so tests can pin it.
public enum TipJarNudge {
    /// Show after this many user-confirmed pastes of a clip, snippet, or pack.
    public static let pasteThreshold = 100
    /// Or after this many 24-hour periods from the recorded first launch, whichever comes first.
    public static let dayThreshold = 14
    public static let dayLength: TimeInterval = 86_400

    public static let message = "Active Clipboard is free. If it's saved you some time, a $5 coffee keeps it that way."
    public static let buyButtonTitle = "Buy a coffee"
    public static let dismissButtonTitle = "Not now"

    public static func isEligible(
        successfulPasteCount: Int,
        firstLaunchAt: Date?,
        now: Date,
        dismissedForever: Bool
    ) -> Bool {
        if dismissedForever {
            return false
        }
        if successfulPasteCount >= pasteThreshold {
            return true
        }
        guard let firstLaunchAt else {
            return false
        }
        let elapsed = now.timeIntervalSince(firstLaunchAt)
        return elapsed >= TimeInterval(dayThreshold) * dayLength
    }
}
