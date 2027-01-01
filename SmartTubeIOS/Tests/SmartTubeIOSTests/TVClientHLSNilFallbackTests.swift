import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - TVClientHLSNilFallbackTests (NW-3-FIX)
//
// Verifies the model-level condition that guards the NW-3-FIX fallback in
// PlaybackViewModel+Loading.swift.
//
// When the TV authenticated client returns a `PlayerInfo` with:
//   - hlsURL = nil
//   - bestAdaptiveVideoURL = nil  (no video-only adaptive stream)
//   - bestAdaptiveAudioURL = nil  (no audio-only adaptive stream)
//
// …the fallback condition fires and the Android client is used instead, avoiding
// an AVFoundationErrorDomain -11828 / NSOSStatusErrorDomain -12847 failure.
//
// The fix lives in PlaybackViewModel+Loading.swift:
//   if info.hlsURL == nil,
//      info.bestAdaptiveVideoURL == nil || info.bestAdaptiveAudioURL == nil { … }
//
// These tests validate the `PlayerInfo` computed properties that feed that
// condition, for the two key TV-client response shapes.

@Suite("NW-3-FIX: TV client HLS-nil fallback condition")
struct TVClientHLSNilFallbackTests {

    // MARK: - Helpers

    private func makeVideo() -> Video {
        Video(id: "test-video", title: "Test", channelTitle: "Channel")
    }

    /// A `PlayerInfo` shaped like a TV-client response for DRM/protected content:
    /// only a muxed MP4 (itag=18, two codecs), no HLS, no adaptive streams.
    private func makeMuxedOnlyPlayerInfo() -> PlayerInfo {
        let muxedFormat = VideoFormat(
            label: "360p",
            width: 640, height: 360, fps: 30,
            mimeType: "video/mp4; codecs=\"avc1.42001E, mp4a.40.2\"",
            url: URL(string: "https://r1---sn-foo.googlevideo.com/videoplayback?itag=18"),
            bitrate: 500_000
        )
        return PlayerInfo(
            video: makeVideo(),
            formats: [muxedFormat],
            hlsURL: nil,
            dashURL: nil,
            captionTracks: [],
            trackingURLs: nil,
            endCards: []
        )
    }

    /// A `PlayerInfo` with adaptive video + audio streams but no HLS (Android-client shape).
    private func makeAdaptivePlayerInfo() -> PlayerInfo {
        let videoFormat = VideoFormat(
            label: "1080p",
            width: 1920, height: 1080, fps: 30,
            mimeType: "video/mp4; codecs=\"avc1.640028\"",
            url: URL(string: "https://r1---sn-foo.googlevideo.com/videoplayback?itag=137"),
            bitrate: 3_000_000
        )
        let audioFormat = VideoFormat(
            label: "Audio",
            width: 0, height: 0, fps: 0,
            mimeType: "audio/mp4; codecs=\"mp4a.40.2\"",
            url: URL(string: "https://r1---sn-foo.googlevideo.com/videoplayback?itag=140"),
            bitrate: 128_000
        )
        return PlayerInfo(
            video: makeVideo(),
            formats: [videoFormat, audioFormat],
            hlsURL: nil,
            dashURL: nil,
            captionTracks: [],
            trackingURLs: nil,
            endCards: []
        )
    }

    // MARK: - Muxed-only (TV client DRM response)

    @Test("Muxed-only TV response: bestAdaptiveVideoURL is nil (muxed codec string excluded)")
    func muxedOnlyAdaptiveVideoURLIsNil() {
        let info = makeMuxedOnlyPlayerInfo()
        // Muxed formats have two codecs separated by ", " — the filter in
        // bestAdaptiveVideoURL requires !mimeType.contains(", ") so it is excluded.
        #expect(info.bestAdaptiveVideoURL == nil)
    }

    @Test("Muxed-only TV response: bestAdaptiveAudioURL is nil")
    func muxedOnlyAdaptiveAudioURLIsNil() {
        let info = makeMuxedOnlyPlayerInfo()
        #expect(info.bestAdaptiveAudioURL == nil)
    }

    // MARK: - Adaptive streams response (no fallback expected)

    @Test("Adaptive-only response: bestAdaptiveVideoURL is non-nil")
    func adaptiveResponseHasVideoURL() {
        let info = makeAdaptivePlayerInfo()
        #expect(info.bestAdaptiveVideoURL != nil)
    }

    @Test("Adaptive-only response: bestAdaptiveAudioURL is non-nil")
    func adaptiveResponseHasAudioURL() {
        let info = makeAdaptivePlayerInfo()
        #expect(info.bestAdaptiveAudioURL != nil)
    }

    // MARK: - NW-3-FIX (extended): Android muxed-only response

    @Test("NW-3-FIX-ANDROID: muxed-only response still has a preferredStreamURL (muxed URL)")
    func androidMuxedOnlyHasPreferredStreamURL() {
        // Confirms the guard is necessary — preferredStreamURL returns a non-nil muxed URL
        // even in this case, so without the guard AVPlayer would be tried and fail.
        let info = makeMuxedOnlyPlayerInfo()
        #expect(
            info.preferredStreamURL != nil,
            "muxed-only response has a preferredStreamURL — guard prevents handing it to AVPlayer")
    }

    // MARK: - Fix #122: Android no-HLS with adaptive streams → use adaptive composition

    @Test("Fix #122: adaptive response preferredStreamURL returns nil (no muxed URL to fall back to)")
    func fix122AdaptiveOnlyPreferredStreamURLIsNil() {
        // When the Android response has only adaptive streams (no muxed MP4 with ", "),
        // preferredStreamURL returns nil — confirming the muxed path cannot be used.
        let info = makeAdaptivePlayerInfo()
        #expect(
            info.preferredStreamURL == nil,
            "Fix #122: adaptive-only response has no muxed URL — must use adaptive composition")
    }
}
