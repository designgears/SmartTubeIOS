import Foundation
import Observation

// MARK: - LiveStatusStore

/// Whether a YouTube card marked LIVE is still live. Feeds (Recommended, Subscriptions, a
/// channel's page) mark a stream live when they load and keep that mark after it ends, until
/// the whole feed reloads. Cards on screen register here; each is checked as it shows and
/// again every `LiveRefresh.freshness` while a page keeps who's live current. An ended
/// stream stays ended (its id becomes the recording).
@MainActor
@Observable
public final class LiveStatusStore {
    public static let shared = LiveStatusStore()

    /// Videos found no longer live.
    public private(set) var ended: Set<String> = []
    /// When each still-live video was last confirmed.
    @ObservationIgnored private var confirmed: [String: Date] = [:]
    /// Live cards on screen, by video id, with how many cards show each.
    @ObservationIgnored private var shown: [String: Int] = [:]
    @ObservationIgnored private var checking: Set<String> = []
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let subscriptions: SubscriptionLiveStore

    init(subscriptions: SubscriptionLiveStore = .shared, now: @escaping () -> Date = Date.init) {
        self.subscriptions = subscriptions
        self.now = now
    }

    /// Whether `video`, marked live, is a stream that has ended — from this store's checks
    /// or the subscription feed's latest read.
    public func hasEnded(_ video: Video) -> Bool {
        video.isLive && (ended.contains(video.id) || subscriptions.hasEnded(video))
    }

    /// `video` as a card should show it: an ended stream as a recording, not live.
    public func current(_ video: Video) -> Video {
        guard hasEnded(video) else { return video }
        var video = video
        video.isLive = false
        video.viewCount = nil  // it counted people watching live, not views
        return video
    }

    /// A card for `video` came on screen: checked now unless recently, then with each
    /// `recheck` while it stays.
    public func show(_ video: Video, api: any InnerTubeAPIProtocol) async {
        guard needsChecks(video) else { return }
        shown[video.id, default: 0] += 1
        await check([video.id], api: api)
    }

    /// The card went away.
    public func hide(_ video: Video) {
        guard let count = shown[video.id] else { return }
        shown[video.id] = count > 1 ? count - 1 : nil
    }

    /// Re-checks the live cards on screen that weren't checked within `LiveRefresh.freshness`.
    public func recheck(api: any InnerTubeAPIProtocol) async {
        await check(Array(shown.keys), api: api)
    }

    /// YouTube streams only (Twitch and Kick cards come from `ExternalLiveStore`, which reads
    /// them fresh), and ones not already known to have ended.
    private func needsChecks(_ video: Video) -> Bool {
        video.isLive && !video.isExternal && !ended.contains(video.id)
    }

    private func check(_ ids: [String], api: any InnerTubeAPIProtocol) async {
        let due = ids.filter { id in
            guard !ended.contains(id), !checking.contains(id) else { return false }
            // The subscription feed's latest read just saw it live.
            if subscriptions.videos.contains(where: { $0.id == id }) { return false }
            guard let last = confirmed[id] else { return true }
            return now().timeIntervalSince(last) >= LiveRefresh.freshness
        }
        guard !due.isEmpty else { return }
        checking.formUnion(due)
        defer { checking.subtract(due) }
        let answers = await withTaskGroup(of: (String, Bool?).self) { group in
            for id in due {
                group.addTask { (id, try? await api.fetchIsLiveNow(videoId: id)) }
            }
            var answers: [(String, Bool?)] = []
            for await answer in group { answers.append(answer) }
            return answers
        }
        let checkedAt = now()
        for (id, live) in answers {
            switch live {
            case false?:
                ended.insert(id)
                confirmed[id] = nil
                shown[id] = nil
            case true?: confirmed[id] = checkedAt
            case nil: break  // no answer: keep what the feed said, try again next time
            }
        }
    }
}
