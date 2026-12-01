import Foundation
import Testing

@testable import SmartTubeIOSCore

@Suite("Low-latency HLS — Kick's segments being encoded")
struct LowLatencyHLSTests {
    private let base = URL(string: "https://example.playlist.live-video.net/v1/playlist/abc.m3u8")!

    /// From a real Kick playlist (trimmed): two complete segments, two being encoded.
    private let media = """
        #EXTM3U
        #EXT-X-TARGETDURATION:6
        #EXT-X-MEDIA-SEQUENCE:194
        #EXT-X-PROGRAM-DATE-TIME:2026-12-01T17:23:13.064Z
        #EXTINF:4.166,live
        https://cdn.example/seg194.ts
        #EXTINF:4.167,live
        seg195.ts
        #EXT-X-PREFETCH:https://cdn.example/seg196.ts
        #EXT-X-PREFETCH:https://cdn.example/seg197.ts
        """

    /// The segment being encoded now joins the list; the one after it, not started yet,
    /// doesn't (AVPlayer gave up on a request that sent nothing for seconds).
    @Test func promotesTheSegmentBeingEncoded() {
        let lines = hlsPromotingPrefetchSegments(media, baseURL: base).components(separatedBy: "\n")
        #expect(!lines.contains { $0.hasPrefix("#EXT-X-PREFETCH") })
        #expect(lines.suffix(2) == ["#EXTINF:4.167,", "https://cdn.example/seg196.ts"])
        #expect(!lines.contains("https://cdn.example/seg197.ts"))
        #expect(lines.contains("https://example.playlist.live-video.net/v1/playlist/seg195.ts"))  // made absolute
    }

    @Test func routesVariantPlaylistsThroughTheLoader() {
        let multivariant = """
            #EXTM3U
            #EXT-X-MEDIA:TYPE=AUDIO,GROUP-ID="a",URI="audio.m3u8"
            #EXT-X-STREAM-INF:BANDWIDTH=8000000,RESOLUTION=1920x1080
            https://example.playlist.live-video.net/v1/playlist/1080.m3u8
            """
        let routed = hlsRoutingPlaylists(multivariant, through: "lowlatencyhls", baseURL: base)
        #expect(routed.contains("lowlatencyhls://example.playlist.live-video.net/v1/playlist/1080.m3u8"))
        #expect(routed.contains(#"URI="lowlatencyhls://example.playlist.live-video.net/v1/playlist/audio.m3u8""#))
        #expect(routed.contains("BANDWIDTH=8000000"))
    }
}
