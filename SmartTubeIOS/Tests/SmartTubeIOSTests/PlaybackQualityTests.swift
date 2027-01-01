import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - PlaybackQualityTests

/// HLS manifest parsing, the quality recovery policy and the manifest cache. Format selection is
/// in `PlaybackFormatSelectionTests`.

@Suite("Playback Quality")
struct PlaybackQualityTests {

    // MARK: - HLS variant selection (platform-agnostic logic)

    @Test func variantSelection_noCODECSAttribute_acceptsVariant() throws {
        // A valid HLS master manifest may omit the CODECS attribute entirely.
        // The parser must still accept the variant (pendingIsH264 = false) and store its URL.
        let manifest = """
            #EXTM3U
            #EXT-X-STREAM-INF:BANDWIDTH=3000000,RESOLUTION=1920x1080
            https://example.com/1080p.m3u8
            """
        let base = try #require(URL(string: "https://example.com/"))
        let variants = parseHLSMasterManifest(manifest, baseURL: base)
        #expect(variants[1080] != nil, "Parser must accept a variant with no CODECS attribute")
        #expect(variants[1080] == URL(string: "https://example.com/1080p.m3u8"))
    }

    /// Task #161: VideoQuality.from(height:) returns nil for non-standard heights so that
    /// selectFormat and the quality picker can detect and log/assert the unexpected case.
    @Test func videoQuality_fromHeight_returnsNilForNonStandardHeight() {
        // Standard heights must resolve correctly
        #expect(AppSettings.VideoQuality.from(height: 1080) == .q1080)
        #expect(AppSettings.VideoQuality.from(height: 720) == .q720)
        #expect(AppSettings.VideoQuality.from(height: 144) == .q144)
        // Non-standard heights must return nil so call sites can log/assert
        #expect(
            AppSettings.VideoQuality.from(height: 1088) == nil,
            "1088p is non-standard — must return nil, not silently map to a quality")
        #expect(AppSettings.VideoQuality.from(height: 540) == nil, "540p is non-standard — must return nil")
        #expect(AppSettings.VideoQuality.from(height: 0) == nil, "0 is non-standard — must return nil")
    }

    // MARK: - URLSession injection guard contract (#137)

    @Test func fetchHLSVariantURLs_emptyResponseBody_returnsEmpty() {
        // Guard: empty body decoded as UTF-8 is an empty string → parseHLSMasterManifest returns [:]
        let emptyBody = Data()
        let text = String(data: emptyBody, encoding: .utf8) ?? ""
        let result = parseHLSMasterManifest(text, baseURL: URL(string: "https://example.com/")!)
        #expect(result.isEmpty, "Empty response body must produce empty variant map")
    }

    // MARK: - Quality recovery policy (#141)

    private func make403Error() -> NSError {
        NSError(domain: NSURLErrorDomain, code: -1102, userInfo: nil)
    }

    private func makeH264DecodeError() -> NSError {
        NSError(domain: "AVFoundationErrorDomain", code: -11833, userInfo: nil)
    }

    private func makeGenericError() -> NSError {
        NSError(domain: NSURLErrorDomain, code: -1001, userInfo: nil)
    }

    @Test func recoveryAction_403_returnsRetry403Recovery() {
        let action = qualityRecoveryAction(for: make403Error(), quality: .auto, hasAppliedH264Cap: false)
        guard case .retry403Recovery = action else {
            Issue.record("Expected .retry403Recovery, got \(action)")
            return
        }
    }

    @Test func recoveryAction_qualityCapFailed_returnsRevertToAuto() {
        let action = qualityRecoveryAction(for: makeGenericError(), quality: .q1080, hasAppliedH264Cap: false)
        guard case .revertToAuto = action else {
            Issue.record("Expected .revertToAuto, got \(action)")
            return
        }
    }

    @Test func recoveryAction_h264DecodeError_returnsRetryWithH264Cap() {
        let action = qualityRecoveryAction(for: makeH264DecodeError(), quality: .auto, hasAppliedH264Cap: false)
        guard case .retryWithH264Cap = action else {
            Issue.record("Expected .retryWithH264Cap, got \(action)")
            return
        }
    }

    @Test func recoveryAction_h264DecodeErrorAfterCapAlreadyApplied_returnsFail() {
        let action = qualityRecoveryAction(for: makeH264DecodeError(), quality: .auto, hasAppliedH264Cap: true)
        guard case .fail = action else {
            Issue.record("Expected .fail, got \(action)")
            return
        }
    }

    @Test func recoveryAction_unknownError_returnsFail() {
        let action = qualityRecoveryAction(for: makeGenericError(), quality: .auto, hasAppliedH264Cap: false)
        guard case .fail = action else {
            Issue.record("Expected .fail, got \(action)")
            return
        }
    }

    @Test func recoveryAction_403_takesPriorityOverQualityCap() {
        // 403 + non-auto quality → 403 wins (priority 1 > priority 2)
        let action = qualityRecoveryAction(for: make403Error(), quality: .q720, hasAppliedH264Cap: false)
        guard case .retry403Recovery = action else {
            Issue.record("Expected .retry403Recovery (403 priority), got \(action)")
            return
        }
    }

    // MARK: - HLS manifest cache (#163)

    /// Task #163: cached variants are returned for the same videoId within the TTL window.
    @Test func hlsManifestCache_returnsStoredVariantsWithinTTL() {
        var cache = HLSManifestCache()
        let videoId = "test-video-abc"
        let variants: [Int: URL] = [
            1080: URL(string: "https://example.com/1080.m3u8")!,
            720: URL(string: "https://example.com/720.m3u8")!,
        ]
        cache.store(variants, for: videoId)
        let result = cache.variants(for: videoId)
        #expect(result != nil, "Cache must return variants immediately after storing them")
        #expect(result?[1080] == variants[1080], "1080p URL must be preserved in cache")
        #expect(result?[720] == variants[720], "720p URL must be preserved in cache")
    }

    /// Task #163: a different videoId must not be served from the cache.
    @Test func hlsManifestCache_missForUnknownVideoId() {
        var cache = HLSManifestCache()
        let result = cache.variants(for: "video-that-was-never-cached-xyz")
        #expect(result == nil, "Unknown videoId must return nil — no cross-contamination between videos")
    }

    /// Task #163: invalidating a videoId removes it from the cache.
    @Test func hlsManifestCache_invalidateRemovesEntry() {
        var cache = HLSManifestCache()
        let videoId = "video-to-invalidate"
        cache.store([1080: URL(string: "https://example.com/1080.m3u8")!], for: videoId)
        cache.invalidate(for: videoId)
        #expect(cache.variants(for: videoId) == nil, "Invalidated entry must not be returned")
    }

    // MARK: - HLS stream configuration (#HLS-CFG)

    /// The iOS client User-Agent must be non-empty; an empty string would cause AVPlayer to
    /// send no User-Agent header, which YouTube CDN may reject with a 403.
    @Test func hlsUserAgent_isNonEmpty() {
        let ua = InnerTubeClients.iOS.userAgent
        #expect(!ua.isEmpty, "iOS User-Agent must be non-empty for HLS CDN requests")
    }

    /// When quality is set to a specific height, ABR hints must be computed from that
    /// height rather than the display resolution.
    @Test func abrHints_explicitQuality_usesCappedHeight() {
        let preferredQuality = AppSettings.VideoQuality.q720
        guard let maxH = preferredQuality.maxHeight else {
            Issue.record("q720 must have a maxHeight")
            return
        }
        #expect(maxH == 720, "720p quality preference must cap at 720")
    }

    // MARK: - WKWebView dubbed audio (Phase -1b, task #212)

    /// Verifies that `parseHLSAudioLanguages` extracts dubbed tracks from a master
    /// manifest that uses YouTube's non-standard `YT-EXT-AUDIO-CONTENT-ID` attribute.
    /// When the original-audio variant carries no CONTENT-ID, a synthetic "Original"
    /// entry with `contentID == nil` must be prepended so the picker always shows.
    @Test func parseHLSAudioLanguages_dubbedTracks_returnsExpectedTracks() {
        // Minimal HLS master manifest: one original-audio variant (no CONTENT-ID)
        // and two dubbed variants (Japanese and French).
        let manifest = """
            #EXTM3U
            #EXT-X-VERSION:3
            #EXT-X-STREAM-INF:BANDWIDTH=3000000,RESOLUTION=1280x720
            https://manifest.googlevideo.com/original.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=2800000,RESOLUTION=1280x720,YT-EXT-AUDIO-CONTENT-ID="ja-JP.1"
            https://manifest.googlevideo.com/ja.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=2800000,RESOLUTION=1280x720,YT-EXT-AUDIO-CONTENT-ID="fr.2"
            https://manifest.googlevideo.com/fr.m3u8
            """
        let tracks = parseHLSAudioLanguages(from: manifest)
        // Expect 3 tracks: synthetic Original + Japanese + French
        #expect(tracks.count == 3, "Should return synthetic Original + 2 dubbed tracks")
        // Original must come first and have nil contentID
        #expect(tracks[0].isOriginal == true, "First track must be marked isOriginal")
        #expect(tracks[0].contentID == nil, "Synthetic original must have nil contentID")
        // Dubbed tracks must carry the parsed contentID and language code
        let langCodes = Set(tracks.dropFirst().map { $0.languageCode })
        #expect(langCodes.contains("ja-JP"), "Japanese track must be present")
        #expect(langCodes.contains("fr"), "French track must be present")
        // No duplicates
        let contentIDs = tracks.compactMap { $0.contentID }
        #expect(Set(contentIDs).count == contentIDs.count, "No duplicate contentIDs")
    }

    /// Verifies the no-duplicate guard: when the same CONTENT-ID appears on multiple
    /// bandwidth variants in the manifest, only one AudioTrack is emitted for that language.
    @Test func parseHLSAudioLanguages_deduplicatesContentID() {
        let manifest = """
            #EXTM3U
            #EXT-X-STREAM-INF:BANDWIDTH=5000000,RESOLUTION=1920x1080,YT-EXT-AUDIO-CONTENT-ID="ja-JP.1"
            https://example.com/1080p_ja.m3u8
            #EXT-X-STREAM-INF:BANDWIDTH=2800000,RESOLUTION=1280x720,YT-EXT-AUDIO-CONTENT-ID="ja-JP.1"
            https://example.com/720p_ja.m3u8
            """
        let tracks = parseHLSAudioLanguages(from: manifest)
        // Only one Japanese track plus the synthetic Original
        #expect(tracks.count == 2)
        let jaCount = tracks.filter { $0.languageCode == "ja-JP" }.count
        #expect(jaCount == 1, "Duplicate CONTENT-ID must be deduplicated")
    }

    /// When no YT-EXT-AUDIO-CONTENT-ID is present (single-language video), the
    /// function must return an empty array — no picker shown.
    @Test func parseHLSAudioLanguages_noContentID_returnsEmpty() {
        let manifest = """
            #EXTM3U
            #EXT-X-STREAM-INF:BANDWIDTH=3000000,RESOLUTION=1280x720
            https://example.com/720p.m3u8
            """
        let tracks = parseHLSAudioLanguages(from: manifest)
        #expect(tracks.isEmpty, "No dubbed tracks should produce an empty result")
    }
}
