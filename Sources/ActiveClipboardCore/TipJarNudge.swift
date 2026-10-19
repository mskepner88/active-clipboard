import Foundation

/// Local, one-time tip nudge. No network. Eligibility is pure so tests can pin it.
public enum TipJarNudge {
    /// Show after this many user-confirmed pastes of a clip, snippet, or pack.
    public static let pasteThreshold = 100
    /// Or after this many 24-hour periods from the recorded first launch, whichever comes first.
    public static let dayThreshold = 14
    public static let dayLength: TimeInterval = 86_400

    public static let message = "Active Clipboard is free. If it has saved you some time, a tip keeps it that way."
    public static let buyButtonTitle = "Leave a tip"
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
