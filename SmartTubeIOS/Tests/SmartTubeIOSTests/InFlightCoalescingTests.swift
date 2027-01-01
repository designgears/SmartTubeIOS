import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - InFlightCoalescingTests
//
// Only the idle case: sharing one fetch between concurrent callers needs a fake API to test.

@Suite("In-flight Coalescing")
struct InFlightCoalescingTests {

    @Test("inFlightPlayerFetch returns nil when no fetch is running")
    func inFlightIsNilWhenIdle() async {
        let videoId = "coalesce-idle-\(Int.random(in: 0..<Int.max))"
        let task = await VideoPreloadCache.shared.inFlightPlayerFetch(videoId: videoId)
        #expect(task == nil)
    }
}
