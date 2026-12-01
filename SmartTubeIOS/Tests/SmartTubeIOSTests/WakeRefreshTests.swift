import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - WakeRefresh

@MainActor
@Suite("WakeRefresh — pages update when the app comes back from sleep")
struct WakeRefreshTests {
    @Test func countsAReturnAfterBeingAwayLongEnough() {
        var clock = Date(timeIntervalSince1970: 0)
        let wake = WakeRefresh(now: { clock })
        wake.wentAway()
        clock += WakeRefresh.minimumAway
        wake.cameBack()
        #expect(wake.wake == 1)
    }

    @Test func aGlanceAwayIsNotAWake() {
        var clock = Date(timeIntervalSince1970: 0)
        let wake = WakeRefresh(now: { clock })
        wake.wentAway()
        clock += WakeRefresh.minimumAway - 1
        wake.cameBack()
        #expect(wake.wake == 0)
        wake.cameBack()  // active again without leaving: nothing
        #expect(wake.wake == 0)
    }

    /// Inactive then background: the time away runs from the first.
    @Test func awayStartsAtTheFirstStep() {
        var clock = Date(timeIntervalSince1970: 0)
        let wake = WakeRefresh(now: { clock })
        wake.wentAway()
        clock += WakeRefresh.minimumAway - 5
        wake.wentAway()
        clock += 5
        wake.cameBack()
        #expect(wake.wake == 1)
    }

    @Test func updatingWhileARefreshRuns() async {
        let wake = WakeRefresh()
        #expect(!wake.isUpdating)
        await wake.refresh { #expect(wake.isUpdating) }
        #expect(!wake.isUpdating)
    }
}

// MARK: - HomeViewModel.refreshInPlace

@MainActor
@Suite("HomeViewModel — refreshing in place after sleep")
struct HomeRefreshInPlaceTests {
    private func video(_ id: String) -> Video { Video(id: id, title: id, channelTitle: "C") }

    @Test func freshListsReplaceTheShelvesAndAnEmptyFetchKeepsOne() async {
        let mock = MockInnerTubeAPI()
        mock.homeRowsResult = [VideoGroup(title: "Recommended", videos: [video("r1")])]
        mock.subscriptionsResult = VideoGroup(title: "Subs", videos: [video("s1")])
        let vm = HomeViewModel(api: mock)
        await vm.refreshInPlace()
        #expect(vm.homeRegularVideos.map(\.id).contains("r1"))
        #expect(vm.sections.first { $0.section.type == .subscriptions }?.videos.map(\.id) == ["s1"])

        // Back from sleep: new recommendations; the subscriptions fetch comes back empty.
        mock.homeRowsResult = [VideoGroup(title: "Recommended", videos: [video("r2")])]
        mock.subscriptionsResult = VideoGroup(title: "Subs", videos: [])
        await vm.refreshInPlace()
        #expect(vm.sections.first { $0.section.type == .home }?.videos.map(\.id) == ["r2"])
        #expect(vm.sections.first { $0.section.type == .subscriptions }?.videos.map(\.id) == ["s1"])
        #expect(!vm.isRefreshing)
    }
}
