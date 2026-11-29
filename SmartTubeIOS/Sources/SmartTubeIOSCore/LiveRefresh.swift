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

    /// A live preview's address made new each `interval`: Twitch and Kick keep one address per
    /// channel for an image they redraw every few minutes, and an image cache would otherwise
    /// show the first frame it saw for as long as it keeps it.
    public static func freshPreview(_ url: URL, at date: Date = Date()) -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        let seconds = Int(interval.components.seconds)
        let slot = Int(date.timeIntervalSince1970) / max(seconds, 1)
        var items = (parts.queryItems ?? []).filter { $0.name != slotParameter }
        items.append(URLQueryItem(name: slotParameter, value: String(slot)))
        parts.queryItems = items
        return parts.url ?? url
    }

    private static let slotParameter = "live_slot"
}
