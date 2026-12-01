import Foundation

// MARK: - LiveRefresh

/// How often who's live is re-checked: `SubscriptionLiveStore` and `ExternalLiveStore`, and
/// the pages that show their streams (Home, Subscriptions, Channels, Twitch, Kick).
public enum LiveRefresh {
    /// A page showing who's live re-checks this often while it's up.
    public static let interval: Duration = .seconds(60)
    /// A refresh this soon after the last one is skipped, so pages opened one after another
    /// share a read. Shorter than `interval`, so a page's own timer always gets a fresh read.
    public static let freshness: TimeInterval = 45

    /// Which `interval` `date` falls in. A live preview is re-read once per slot: Twitch and
    /// Kick keep one address per channel for an image they redraw every few minutes, and an
    /// image cache would otherwise show the first frame it saw for as long as it keeps it.
    /// The address itself is left alone (Kick's thumbnail endpoint answers 400 to any
    /// parameter it doesn't know).
    public static func previewSlot(at date: Date = Date()) -> Int {
        Int(date.timeIntervalSince1970) / max(Int(interval.components.seconds), 1)
    }
}
