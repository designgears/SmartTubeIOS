import AVFoundation
import Foundation
import Testing

@testable import SmartTubeIOS
@testable import SmartTubeIOSCore

// MARK: - LiveDelayTests

@Suite("Live delay — how far behind live streams play")
@MainActor
struct LiveDelayTests {
    @Test func automaticLeavesItToThePlayer() {
        #expect(LiveDelay.automatic.offset(holdBack: 18) == nil)
        #expect(LiveDelay.automatic.title == "Automatic")
        #expect(LiveDelay.seconds10.seconds == 10)
        #expect(LiveDelay.seconds10.title == "10 s")
    }

    /// Lowest is one segment, whatever the stream's: Kick's player holds back 18 s (6 s
    /// segments), YouTube's 15 s (5 s segments).
    @Test func lowestIsOneSegment() {
        #expect(LiveDelay.lowest.title == "Lowest")
        #expect(LiveDelay.lowest.offset(holdBack: 18) == 6)
        #expect(LiveDelay.lowest.offset(holdBack: 15) == 5)
        #expect(LiveDelay.lowest.offset(holdBack: .nan) == nil)
        #expect(LiveDelay.lowest.startingOffset == 6)
        #expect(LiveDelay.automatic.startingOffset == nil)
        #expect(LiveDelay.seconds20.startingOffset == 20)
    }

    /// Closer than one segment leaves nothing to play (measured: it ended 30 s behind).
    @Test func neverUnderOneSegment() {
        #expect(LiveDelay.seconds6.offset(holdBack: 30) == 10)
        #expect(LiveDelay.seconds20.offset(holdBack: 18) == 20)
    }

    @Test func rememberedAndDefaultsToLowest() throws {
        var settings = AppSettings()
        #expect(settings.liveDelay == .lowest)
        settings.liveDelay = .seconds20
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.liveDelay == .seconds20)
        // Settings saved before it existed, or with a value no longer offered.
        let old = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        #expect(old.liveDelay == .lowest)
        let dropped = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"liveDelay": 2}"#.utf8))
        #expect(dropped.liveDelay == .lowest)
    }

    /// Every new item gets it: the chosen distance from live, and kept there after stalls.
    @Test func appliedToTheItem() throws {
        let vm = PlaybackViewModel()
        var settings = AppSettings()
        settings.liveDelay = .seconds15
        vm.updateSettings(settings)
        let item = AVPlayerItem(url: try #require(URL(string: "https://example.invalid/live.m3u8")))
        vm.applyLiveDelay(to: item)
        #expect(item.configuredTimeOffsetFromLive.seconds == 15)
        #expect(item.automaticallyPreservesTimeOffsetFromLive)
    }

    @Test func automaticStillHoldsTheDistanceAfterStalls() throws {
        let vm = PlaybackViewModel()
        var settings = AppSettings()
        settings.liveDelay = .automatic
        vm.updateSettings(settings)
        let item = AVPlayerItem(url: try #require(URL(string: "https://example.invalid/live.m3u8")))
        let playerDefault = item.configuredTimeOffsetFromLive
        vm.applyLiveDelay(to: item)
        #expect(item.automaticallyPreservesTimeOffsetFromLive)
        #expect(item.configuredTimeOffsetFromLive == playerDefault)
    }

    /// Seen on Kick: the seekable range ended at 11.2 s with an 18 s hold-back, so the edge was
    /// at 29.2 s and a 6 s delay plays from 23.2 s.
    @Test func targetIsTheDelayBehindTheEdgePastTheHoldBack() {
        let target = PlaybackViewModel.liveDelayTarget(seekableStart: 0, seekableEnd: 11.167, holdBack: 18, delay: 6)
        #expect(abs((target ?? 0) - 23.167) < 0.001)
    }

    /// A delay longer than the stream keeps (Kick's window is about 30 s) starts at its oldest.
    @Test func targetStaysInsideTheWindow() {
        #expect(PlaybackViewModel.liveDelayTarget(seekableStart: 5, seekableEnd: 11, holdBack: 18, delay: 60) == 5)
        #expect(PlaybackViewModel.liveDelayTarget(seekableStart: 0, seekableEnd: .nan, holdBack: 18, delay: 6) == nil)
    }
}
