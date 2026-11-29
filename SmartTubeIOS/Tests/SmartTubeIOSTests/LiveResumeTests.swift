import Foundation
import Testing

@testable import SmartTubeIOS
@testable import SmartTubeIOSCore

// MARK: - LiveResumeTests

@Suite("Resume position — live streams join at the live edge")
@MainActor
struct LiveResumeTests {
    @Test func aVideoResumesWhereItWasLeft() {
        let vm = PlaybackViewModel()
        vm.currentVideo = Video(id: "vod", title: "VOD", channelTitle: "C")
        vm.savedPositionToRestore = 120
        #expect(vm.takePositionToRestore() == 120)
        #expect(vm.takePositionToRestore() == nil)  // used once
    }

    /// A saved spot (or a reload's old time) means nothing in a new live window: seeking to
    /// it started the stream behind live.
    @Test func aLiveStreamDoesNot() {
        let vm = PlaybackViewModel()
        vm.currentVideo = Video(id: "live", title: "Live", channelTitle: "C", isLive: true)
        vm.savedPositionToRestore = 120
        #expect(vm.takePositionToRestore() == nil)
        #expect(vm.savedPositionToRestore == nil)  // nothing left for the next item
    }
}
