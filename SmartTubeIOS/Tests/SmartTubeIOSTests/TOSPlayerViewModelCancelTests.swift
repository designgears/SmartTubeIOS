#if !os(tvOS)
import SmartTubeIOSCore
import Testing

@testable import SmartTubeIOS

/// Regression a013be1c: a sponsor or navigation fetch still in flight when the player closes
/// must be cancelled, or it writes into a view model nobody shows any more.
@Suite("TOSPlayerViewModel.cancel()")
@MainActor
struct TOSPlayerViewModelCancelTests {

    @Test("cancels the sponsor and navigation fetches in flight")
    func cancelsFetchesInFlight() {
        let vm = TOSPlayerViewModel(videoId: "test_cancel", api: InnerTubeAPI())
        let sponsor = Task<Void, Never> {}
        let navigation = Task<Void, Never> {}
        vm.sponsorTask = sponsor
        vm.navigationTask = navigation

        vm.cancel()

        #expect(sponsor.isCancelled)
        #expect(navigation.isCancelled)
    }
}
#endif
