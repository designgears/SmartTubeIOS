import Foundation
import Observation

// MARK: - WakeRefresh

/// The app coming back after being away (the Apple TV woke from sleep, or the user returned
/// from another app): pages re-read what they show, and an "Updating" tag is up while they do.
///
/// `wake` goes up by one each time the app is back after at least `minimumAway`; a page
/// keeps the last value it handled and refreshes when it sees a newer one, also when it
/// next comes on screen (a tab that wasn't showing at the time). `isUpdating` is true while
/// any page's refresh started through `refresh(_:)` runs.
@MainActor
@Observable
public final class WakeRefresh {
    public static let shared = WakeRefresh()

    /// Away for less than this (a glance at another app) isn't worth re-reading everything.
    public static let minimumAway: TimeInterval = 60

    public private(set) var wake = 0
    /// Refreshes under way.
    public private(set) var running = 0
    public var isUpdating: Bool { running > 0 }

    @ObservationIgnored private var awaySince: Date?
    @ObservationIgnored private let now: () -> Date

    init(now: @escaping () -> Date = Date.init) {
        self.now = now
    }

    /// The app left the foreground (inactive or background); the first call counts.
    public func wentAway() {
        if awaySince == nil { awaySince = now() }
    }

    /// The app is active again.
    public func cameBack() {
        defer { awaySince = nil }
        guard let awaySince, now().timeIntervalSince(awaySince) >= Self.minimumAway else { return }
        wake += 1
    }

    /// Runs a page's refresh with the "Updating" tag up.
    public func refresh(_ work: () async -> Void) async {
        running += 1
        defer { running -= 1 }
        await work()
    }
}
