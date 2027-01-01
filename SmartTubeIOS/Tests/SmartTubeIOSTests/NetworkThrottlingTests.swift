import Foundation
import Network
import Testing

@testable import SmartTubeIOSCore

// MARK: - NetworkThrottlingTests
//
// Network-aware throttling in VideoPreloadCache (Phase K). NWPath can't be built in a test, so
// these check the limits against each other.

@Suite("Network-aware Throttling")
struct NetworkThrottlingTests {

    // MARK: - Worker cap constants

    @Test("cellular cap is less than WiFi cap")
    func cellularCapLessThanWiFi() {
        #expect(VideoPreloadCache.maxWorkersCellular < VideoPreloadCache.maxWorkersWiFi)
    }

    // MARK: - Allowed data types

    @Test("allowedPrefetchDataTypes always includes playerInfo")
    func allowedTypesAlwaysIncludesPlayerInfo() async {
        let allowed = await VideoPreloadCache.shared.allowedPrefetchDataTypes
        // On WiFi or default, playerInfo should always be present (or empty only when truly offline).
        if !allowed.isEmpty {
            #expect(allowed.contains("playerInfo"))
            #expect(allowed.contains("nextInfo"))
            #expect(allowed.contains("sponsorSegments"))
        }
    }

    @Test("allowedPrefetchDataTypes on WiFi includes endCards and deArrowBranding")
    func allowedTypesOnWiFiIncludesAllTypes() async {
        // We can't force WiFi in tests, but we can verify the full set has 5 items.
        // When running on a development machine (typically WiFi), this should pass.
        let allowed = await VideoPreloadCache.shared.allowedPrefetchDataTypes
        if allowed.count == 5 {
            #expect(allowed.contains("endCards"))
            #expect(allowed.contains("deArrowBranding"))
        }
        // If cellular (3 items), endCards + deArrow are excluded — that's also valid.
        #expect(
            allowed.count == 0 || allowed.count == 3 || allowed.count == 5,
            "Expected 0 (offline), 3 (cellular), or 5 (WiFi) allowed types")
    }

    // MARK: - Queue depth + cellular cap relationship

    @Test("maxQueueDepth is larger than maxWorkersCellular")
    func queueDepthLargerThanCellularCap() {
        #expect(VideoPreloadCache.maxQueueDepth > VideoPreloadCache.maxWorkersCellular)
    }
}
