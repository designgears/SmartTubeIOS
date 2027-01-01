import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - VideoPreloadCacheTTLTests
//
// CacheEntry.isExpired reflects whether the entry is within its TTL window.
// No network calls, no actor isolation needed — CacheEntry is a plain struct.

@Suite("Video Preload Cache TTL")
struct VideoPreloadCacheTTLTests {

    // MARK: - CacheEntry.isExpired logic

    @Test("Entry stored 1 s past TTL is expired")
    func entryAtExactTTLBoundaryIsExpired() {
        // Production code: elapsed > ttl. One second past TTL → definitely expired.
        let oneSecondPast = Date(timeIntervalSinceNow: -3601)
        let entry = VideoPreloadCache.CacheEntry(value: 1, storedAt: oneSecondPast, ttl: 3600)
        #expect(entry.isExpired)
    }

    @Test("Entry stored just under the TTL is not expired")
    func entryJustUnderTTLIsNotExpired() {
        // 1 second less than the TTL — should still be fresh
        let nearlyExpired = Date(timeIntervalSinceNow: -3599)
        let entry = VideoPreloadCache.CacheEntry(value: 1, storedAt: nearlyExpired, ttl: 3600)
        #expect(!entry.isExpired)
    }

    // MARK: - Stale-While-Revalidate (SWR)

    @Test("Absent nextInfo returns nil with empty staleFields")
    func absentNextInfoHasEmptyStaleFields() async {
        let videoId = "swr-miss-\(Int.random(in: 0..<Int.max))"
        let cached = await VideoPreloadCache.shared.consume(videoId: videoId)
        #expect(cached.nextInfo == nil)
        #expect(!cached.staleFields.contains(.nextInfo))
    }

    @Test("staleFields is empty for a fully-fresh consume result")
    func fullyFreshConsumeHasEmptyStaleFields() async {
        let videoId = "swr-all-fresh-\(Int.random(in: 0..<Int.max))"
        let video = Video(id: videoId, title: "T", channelTitle: "C", thumbnailURL: nil)
        let info = PlayerInfo(
            video: video,
            formats: [],
            hlsURL: URL(string: "https://example.com/hls.m3u8"),
            dashURL: nil, captionTracks: [], trackingURLs: nil, endCards: []
        )
        let nextInfo = NextInfo(relatedVideos: [], likeStatus: .none, chapters: [])
        await VideoPreloadCache.shared.store(playerInfo: info, for: videoId)
        await VideoPreloadCache.shared.store(nextInfo: nextInfo, for: videoId)
        let cached = await VideoPreloadCache.shared.consume(videoId: videoId)
        // Both entries were just stored — nothing should be stale
        #expect(cached.staleFields.isEmpty)
        #expect(cached.playerInfo != nil)
        #expect(cached.nextInfo != nil)
    }
}
