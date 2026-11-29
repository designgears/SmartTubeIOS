import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - SubscriptionLiveStore

@MainActor
@Suite("SubscriptionLiveStore — subscribed channels live now")
struct SubscriptionLiveStoreTests {
    private func video(_ id: String, channel: String, channelId: String? = nil, live: Bool) -> Video {
        Video(id: id, title: id, channelTitle: channel, channelId: channelId, isLive: live)
    }

    @Test func collectsLiveStreamsAcrossFeedPages() async {
        let mock = MockInnerTubeAPI()
        mock.subscriptionsResult = VideoGroup(
            title: "Subs",
            videos: [
                video("live1", channel: "Coconut B", channelId: "@TheCoconutB", live: true),
                video("vod", channel: "The B1M", live: false),
            ],
            nextPageToken: nil)
        let store = SubscriptionLiveStore()
        await store.refresh(api: mock, token: "token")
        #expect(store.videos.map(\.id) == ["live1"])
        // Signed in before the first read, however early the screen asks.
        #expect(mock.calls.first == MockInnerTubeAPI.Call(method: "setAuthToken", args: ["token"]))
        // The feed names the channel by handle; the Channels list by UC ID and name.
        #expect(store.isLive(Channel(id: "UCcoconut", title: "Coconut B")))
        #expect(!store.isLive(Channel(id: "UCb1m", title: "The B1M")))
    }

    @Test func readsAtMostThePageLimitAndNotTooOften() async {
        let mock = MockInnerTubeAPI()
        mock.subscriptionsResult = VideoGroup(
            title: "Subs", videos: [video("live1", channel: "A", live: true)], nextPageToken: "more")
        var clock = Date(timeIntervalSince1970: 0)
        let store = SubscriptionLiveStore(now: { clock })
        await store.refresh(api: mock, token: "token")
        #expect(mock.calls.filter { $0.method == "fetchSubscriptions" }.count == SubscriptionLiveStore.pages)
        await store.refresh(api: mock, token: "token")
        #expect(mock.calls.filter { $0.method == "fetchSubscriptions" }.count == SubscriptionLiveStore.pages)
        clock += SubscriptionLiveStore.freshness + 1
        await store.refresh(api: mock, token: "token")
        #expect(mock.calls.filter { $0.method == "fetchSubscriptions" }.count == SubscriptionLiveStore.pages * 2)
    }

    @Test func aFailedReadKeepsWhatIsShown() async {
        let mock = MockInnerTubeAPI()
        mock.subscriptionsResult = VideoGroup(title: "Subs", videos: [video("live1", channel: "A", live: true)])
        var clock = Date(timeIntervalSince1970: 0)
        let store = SubscriptionLiveStore(now: { clock })
        await store.refresh(api: mock, token: "token")
        mock.errorToThrow = URLError(.notConnectedToInternet)
        clock += SubscriptionLiveStore.freshness + 1
        await store.refresh(api: mock, token: "token")
        #expect(store.videos.map(\.id) == ["live1"])
    }

    @Test func aStreamThatEndedIsNoLongerLive() async {
        let mock = MockInnerTubeAPI()
        // The feed now lists the finished stream as a recording.
        mock.subscriptionsResult = VideoGroup(
            title: "Subs",
            videos: [video("ended", channel: "A", live: false), video("live2", channel: "B", live: true)])
        let store = SubscriptionLiveStore()
        await store.refresh(api: mock, token: "token")
        // A Subscriptions page loaded earlier still marks it live.
        #expect(store.hasEnded(video("ended", channel: "A", live: true)))
        #expect(!store.hasEnded(video("live2", channel: "B", live: true)))
        // Past the pages read: unknown, so it stays.
        #expect(!store.hasEnded(video("deep", channel: "C", live: true)))
    }
}

// MARK: - LiveStatusStore

@MainActor
@Suite("LiveStatusStore — LIVE tags on cards stay true")
struct LiveStatusStoreTests {
    private func live(_ id: String) -> Video {
        Video(id: id, title: id, channelTitle: "C", viewCount: 6900, isLive: true)
    }

    private func checks(_ mock: MockInnerTubeAPI) -> [String] {
        mock.calls.filter { $0.method == "fetchIsLiveNow" }.flatMap(\.args).sorted()
    }

    @Test func anEndedStreamShowsAsARecording() async {
        let mock = MockInnerTubeAPI()
        mock.liveNowResults = ["old": false, "on": true]
        let store = LiveStatusStore(subscriptions: SubscriptionLiveStore())
        await store.show(live("old"), api: mock)
        await store.show(live("on"), api: mock)
        await store.show(live("unknown"), api: mock)  // no answer: the feed's word stands
        #expect(store.hasEnded(live("old")) && !store.hasEnded(live("on")) && !store.hasEnded(live("unknown")))
        let shown = store.current(live("old"))
        #expect(!shown.isLive && shown.viewCount == nil)
        #expect(store.current(live("on")).isLive)
    }

    @Test func rechecksOnlyCardsOnScreenAndNotTooOften() async {
        let mock = MockInnerTubeAPI()
        mock.liveNowResults = ["a": true, "b": true]
        var clock = Date(timeIntervalSince1970: 0)
        let store = LiveStatusStore(subscriptions: SubscriptionLiveStore(), now: { clock })
        await store.show(live("a"), api: mock)
        await store.show(live("b"), api: mock)
        await store.recheck(api: mock)
        #expect(checks(mock) == ["a", "b"])  // just checked
        store.hide(live("b"))
        clock += LiveRefresh.freshness
        await store.recheck(api: mock)
        #expect(checks(mock) == ["a", "a", "b"])  // b left the screen
        // An ended stream isn't asked about again.
        mock.liveNowResults["a"] = false
        clock += LiveRefresh.freshness
        await store.recheck(api: mock)
        clock += LiveRefresh.freshness
        await store.recheck(api: mock)
        await store.show(live("a"), api: mock)
        #expect(checks(mock) == ["a", "a", "a", "b"])
    }

    @Test func trustsTheSubscriptionFeedsLatestRead() async {
        let mock = MockInnerTubeAPI()
        mock.subscriptionsResult = VideoGroup(
            title: "Subs",
            videos: [
                Video(id: "on", title: "on", channelTitle: "A", isLive: true),
                Video(id: "over", title: "over", channelTitle: "B", isLive: false),
            ])
        let subscriptions = SubscriptionLiveStore()
        await subscriptions.refresh(api: mock, token: "token")
        let store = LiveStatusStore(subscriptions: subscriptions)
        await store.show(live("on"), api: mock)
        #expect(checks(mock).isEmpty)  // seen live just now
        #expect(store.hasEnded(live("over")))  // the feed lists it as a recording
    }

    @Test func twitchAndKickCardsAreNotChecked() async {
        let mock = MockInnerTubeAPI()
        let store = LiveStatusStore(subscriptions: SubscriptionLiveStore())
        await store.show(Video(id: "twitch:live:x", title: "x", channelTitle: "X", isLive: true), api: mock)
        #expect(checks(mock).isEmpty)
    }
}

// MARK: - LiveRefresh

@Suite("LiveRefresh — live previews re-read")
struct LiveRefreshTests {
    @Test func previewAddressChangesEachInterval() throws {
        let url = try #require(URL(string: "https://cdn.example/live_user_a-640x360.jpg?x=1"))
        let start = Date(timeIntervalSince1970: 6000)
        let seconds = TimeInterval(LiveRefresh.interval.components.seconds)
        let first = LiveRefresh.freshPreview(url, at: start)
        #expect(first == LiveRefresh.freshPreview(url, at: start + seconds / 2))  // cache keys hold
        #expect(first != LiveRefresh.freshPreview(url, at: start + seconds))
        #expect(first.query?.contains("x=1") == true)
        // Re-stamping replaces the slot rather than adding another.
        let restamped = LiveRefresh.freshPreview(first, at: start + seconds)
        #expect(restamped.query?.components(separatedBy: "live_slot").count == 2)
        #expect(LiveRefresh.freshness < TimeInterval(LiveRefresh.interval.components.seconds))
    }
}

// MARK: - ChannelSort

@Suite("ChannelSort — the Channels page order")
struct ChannelSortTests {
    private let channels = [
        Channel(id: "1", title: "beta"), Channel(id: "2", title: "Alpha"), Channel(id: "3", title: "Gamma"),
    ]

    @Test func livesFirstInEveryOrder() {
        let live: (Channel) -> Bool = { $0.id == "3" }
        #expect(ChannelSort.youTube.sorted(channels, isLive: live).map(\.id) == ["3", "1", "2"])
        #expect(ChannelSort.alphabetical.sorted(channels, isLive: live).map(\.id) == ["3", "2", "1"])
        #expect(ChannelSort.reverseAlphabetical.sorted(channels, isLive: live).map(\.id) == ["3", "1", "2"])
    }

    @Test func alphabeticalIgnoresCase() {
        #expect(ChannelSort.alphabetical.sorted(channels) { _ in false }.map(\.title) == ["Alpha", "beta", "Gamma"])
    }

    @Test func remembered() throws {
        var settings = AppSettings()
        #expect(settings.channelSort == .youTube)
        settings.channelSort = .alphabetical
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.channelSort == .alphabetical)
    }
}
