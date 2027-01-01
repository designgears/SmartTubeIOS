import AVFoundation
import Foundation
import Testing

@testable import SmartTubeIOS
@testable import SmartTubeIOSCore

/// The quality rules in `PlaybackQualityManager`, called directly. They replace tests that
/// checked a pasted copy of these functions, which kept passing whatever the app did.
@Suite("Playback format selection")
@MainActor
struct PlaybackFormatSelectionTests {

    private func format(
        _ height: Int, _ codec: String, fps: Int = 30, bitrate: Int = 1_000_000, hasURL: Bool = true
    ) -> VideoFormat {
        let container = codec == "vp9" ? "video/webm" : "video/mp4"
        return VideoFormat(
            label: "\(height)p \(codec)", width: height * 16 / 9, height: height, fps: fps,
            mimeType: "\(container); codecs=\"\(codec)\"",
            url: hasURL ? URL(string: "https://cdn.example.com/\(height)-\(codec)") : nil, bitrate: bitrate)
    }

    // MARK: - selectBestVideoFormat

    /// AV1 from the Android clients needs a pot token and returns 403, so a smaller H.264 wins.
    @Test("H.264 wins over a larger AV1, unless the setting is off")
    func prefersH264() {
        let formats = [format(2160, "av01"), format(720, "avc1"), format(1080, "avc1")]
        let best = PlaybackQualityManager.selectBestVideoFormat(from: formats, preferredMaxHeight: nil)
        #expect(best?.label == "1080p avc1")
        let largest = PlaybackQualityManager.selectBestVideoFormat(
            from: formats, preferredMaxHeight: nil, preferH264: false)
        #expect(largest?.label == "2160p av01")
    }

    @Test(
        "stays at or below the height cap, and takes the best there is when nothing fits",
        arguments: [(1080, "1080p av01"), (800, "720p av01"), (480, "2160p av01")])
    func heightCap(cap: Int, expected: String) {
        let formats = [format(720, "av01"), format(2160, "av01"), format(1080, "av01")]
        let best = PlaybackQualityManager.selectBestVideoFormat(from: formats, preferredMaxHeight: cap)
        #expect(best?.label == expected)
    }

    @Test("never picks WebM, muxed streams or formats without a URL")
    func skipsUnplayable() {
        let formats = [format(2160, "vp9"), format(1080, "avc1, mp4a"), format(720, "avc1", hasURL: false)]
        #expect(PlaybackQualityManager.selectBestVideoFormat(from: formats, preferredMaxHeight: nil) == nil)
    }

    // MARK: - deduplicatedVideoFormats

    @Test("the picker lists playable MP4 only: height, then frame rate, then H.264, then bitrate")
    func pickerOrder() {
        let listed = PlaybackQualityManager.deduplicatedVideoFormats([
            format(1080, "av01"), format(1080, "avc1", bitrate: 1), format(1080, "avc1", bitrate: 2),
            format(720, "avc1", fps: 60), format(1080, "av01", fps: 60),
            format(2160, "vp9"), format(0, "avc1"), format(480, "avc1", hasURL: false),
        ])
        #expect(
            listed.map { "\($0.label) \($0.fps) \($0.bitrate ?? 0)" } == [
                "1080p av01 60 1000000", "1080p avc1 30 2", "1080p avc1 30 1", "1080p av01 30 1000000",
                "720p avc1 60 1000000",
            ])
    }

    // MARK: - peakBitRate

    @Test(
        "the bitrate cap is the one for the height, or for the next height below",
        arguments: [(2160, 45_000_000.0), (1080, 15_000_000), (1200, 15_000_000), (360, 1_500_000), (144, 1_500_000)])
    func bitrateCap(height: Int, expected: Double) {
        #expect(PlaybackQualityManager(player: AVPlayer()).peakBitRate(for: height) == expected)
    }
}
