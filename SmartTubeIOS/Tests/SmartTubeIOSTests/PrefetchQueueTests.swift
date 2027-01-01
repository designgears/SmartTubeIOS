import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - PrefetchQueueTests
//
// PrefetchPriority's order, which decides what the VideoPreloadCache queue drops first.

@Suite("Prefetch Priority Queue")
struct PrefetchQueueTests {

    // MARK: - Priority ordering

    @Test("speculative < visible < immediate < userFocused")
    func priorityOrdering() {
        #expect(PrefetchPriority.speculative < .visible)
        #expect(PrefetchPriority.visible < .immediate)
        #expect(PrefetchPriority.immediate < .userFocused)
    }
}
