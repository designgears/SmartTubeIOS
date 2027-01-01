import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - HideShortsFilterTests
//
// Which videos the parsers mark as Shorts. The views hide those when `hideShorts` is on.

@Suite("Hide Shorts: isShort detection")
struct HideShortsFilterTests {

    // MARK: - AppSettings default

    @Test("AppSettings default has hideShorts == false")
    func appSettingsDefaultHideShortsFalse() {
        let settings = AppSettings()
        #expect(settings.hideShorts == false)
    }

    // MARK: - Task #55: parseLockupViewModel sets isShort correctly

    /// Builds a minimal lockupViewModel JSON blob with a reelWatchEndpoint and confirms
    /// the parser marks the resulting Video as isShort == true.
    @Test("lockupViewModel with reelWatchEndpoint is parsed as a Short")
    func lockupViewModelReelEndpoint_isShortTrue() async throws {
        let lockupVM: [String: Any] = [
            "rendererContext": [
                "commandContext": [
                    "onTap": [
                        "innertubeCommand": [
                            "reelWatchEndpoint": ["videoId": "SHORT_ID_1"]
                        ]
                    ]
                ]
            ]
        ]
        let json: [String: Any] = [
            "items": [["lockupViewModel": lockupVM]]
        ]
        let api = InnerTubeAPI()
        let group = try await api.parseVideoGroupForTesting(json, title: nil)
        #expect(group.videos.count == 1, "Short should be parsed from reelWatchEndpoint")
        #expect(group.videos.first?.id == "SHORT_ID_1")
        #expect(group.videos.first?.isShort == true, "Video from reelWatchEndpoint must have isShort == true")
    }

    /// Builds a minimal lockupViewModel JSON blob with a watchEndpoint and confirms
    /// the parser marks the resulting Video as isShort == false.
    @Test("lockupViewModel with watchEndpoint is parsed as a regular video")
    func lockupViewModelWatchEndpoint_isShortFalse() async throws {
        let lockupVM: [String: Any] = [
            "rendererContext": [
                "commandContext": [
                    "onTap": [
                        "innertubeCommand": [
                            "watchEndpoint": ["videoId": "VIDEO_ID_1"]
                        ]
                    ]
                ]
            ]
        ]
        let json: [String: Any] = [
            "items": [["lockupViewModel": lockupVM]]
        ]
        let api = InnerTubeAPI()
        let group = try await api.parseVideoGroupForTesting(json, title: nil)
        #expect(group.videos.count == 1, "Regular video should be parsed from watchEndpoint")
        #expect(group.videos.first?.id == "VIDEO_ID_1")
        #expect(group.videos.first?.isShort == false, "Video from watchEndpoint must have isShort == false")
    }

    @Test("lockupViewModel: only the Short of a mixed shelf is marked")
    func lockupViewModelMixedShelf() async throws {
        let shortVM: [String: Any] = [
            "rendererContext": [
                "commandContext": [
                    "onTap": [
                        "innertubeCommand": [
                            "reelWatchEndpoint": ["videoId": "SHORT_ID_2"]
                        ]
                    ]
                ]
            ]
        ]
        let videoVM: [String: Any] = [
            "rendererContext": [
                "commandContext": [
                    "onTap": [
                        "innertubeCommand": [
                            "watchEndpoint": ["videoId": "VIDEO_ID_2"]
                        ]
                    ]
                ]
            ]
        ]
        let json: [String: Any] = [
            "items": [
                ["lockupViewModel": shortVM],
                ["lockupViewModel": videoVM],
            ]
        ]
        let api = InnerTubeAPI()
        let group = try await api.parseVideoGroupForTesting(json, title: nil)
        #expect(group.videos.map(\.id) == ["SHORT_ID_2", "VIDEO_ID_2"])
        #expect(group.videos.map(\.isShort) == [true, false])
    }
}

// MARK: - Task #231: parsePlaylistVideoRenderer isShort detection (BUG-019)

extension HideShortsFilterTests {

    private func playlistVideoRendererJSON(videoId: String, extras: [String: Any] = [:]) -> [String: Any] {
        var renderer: [String: Any] = [
            "videoId": videoId,
            "title": ["simpleText": videoId],
            "shortBylineText": ["runs": [["text": "Channel"]]],
            "thumbnail": ["thumbnails": [["url": "https://example.com/thumb.jpg", "width": 120, "height": 90]]],
        ]
        for (k, v) in extras { renderer[k] = v }
        return ["playlistVideoRenderer": renderer]
    }

    @Test("playlistVideoRenderer with reelWatchEndpoint is parsed as a Short")
    func playlistVideoRendererReelEndpoint_isShortTrue() async throws {
        let json: [String: Any] = [
            "items": [
                playlistVideoRendererJSON(
                    videoId: "SHORT_PV_1",
                    extras: [
                        "navigationEndpoint": ["reelWatchEndpoint": ["videoId": "SHORT_PV_1"]],
                        "lengthText": ["simpleText": "0:30"],
                    ])
            ]
        ]
        let api = InnerTubeAPI()
        let group = try await api.parseVideoGroupForTesting(json, title: nil)
        #expect(group.videos.count == 1)
        #expect(group.videos.first?.id == "SHORT_PV_1")
        #expect(group.videos.first?.isShort == true, "playlistVideoRenderer with reelWatchEndpoint must be isShort")
    }

    @Test("playlistVideoRenderer with watchEndpoint is parsed as a regular video")
    func playlistVideoRendererWatchEndpoint_isShortFalse() async throws {
        let json: [String: Any] = [
            "items": [
                playlistVideoRendererJSON(
                    videoId: "VIDEO_PV_1",
                    extras: [
                        "navigationEndpoint": ["watchEndpoint": ["videoId": "VIDEO_PV_1"]],
                        "lengthText": ["simpleText": "5:00"],
                    ])
            ]
        ]
        let api = InnerTubeAPI()
        let group = try await api.parseVideoGroupForTesting(json, title: nil)
        #expect(group.videos.count == 1)
        #expect(group.videos.first?.id == "VIDEO_PV_1")
        #expect(group.videos.first?.isShort == false, "playlistVideoRenderer with watchEndpoint must not be isShort")
    }

    @Test("playlistVideoRenderer: only the Short of a mixed list is marked")
    func playlistVideoRendererMixedList() async throws {
        let json: [String: Any] = [
            "items": [
                playlistVideoRendererJSON(
                    videoId: "SHORT_PV_2",
                    extras: [
                        "navigationEndpoint": ["reelWatchEndpoint": ["videoId": "SHORT_PV_2"]],
                        "lengthText": ["simpleText": "0:45"],
                    ]),
                playlistVideoRendererJSON(
                    videoId: "VIDEO_PV_2",
                    extras: [
                        "navigationEndpoint": ["watchEndpoint": ["videoId": "VIDEO_PV_2"]],
                        "lengthText": ["simpleText": "10:00"],
                    ]),
            ]
        ]
        let api = InnerTubeAPI()
        let group = try await api.parseVideoGroupForTesting(json, title: nil)
        #expect(group.videos.map(\.id) == ["SHORT_PV_2", "VIDEO_PV_2"])
        #expect(group.videos.map(\.isShort) == [true, false])
    }

    @Test("playlistVideoRenderer with reelWatchEndpoint but long duration is NOT a Short")
    func playlistVideoRendererReelEndpointLongDuration_isShortFalse() async throws {
        // Duration guard: 3 min 01 sec > 180 s → should NOT be classified as Short
        let json: [String: Any] = [
            "items": [
                playlistVideoRendererJSON(
                    videoId: "LONG_PV_1",
                    extras: [
                        "navigationEndpoint": ["reelWatchEndpoint": ["videoId": "LONG_PV_1"]],
                        "lengthText": ["simpleText": "3:01"],
                    ])
            ]
        ]
        let api = InnerTubeAPI()
        let group = try await api.parseVideoGroupForTesting(json, title: nil)
        #expect(group.videos.count == 1)
        #expect(
            group.videos.first?.isShort == false, "Video > 180s with reelWatchEndpoint must not be classified as Short")
    }
}
