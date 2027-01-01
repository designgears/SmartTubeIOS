import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - Mock helpers

private struct MockQueueLoader: QueuedPlaylistLoader {
    let stubbedVideos: [Video]?
    let expectedPlaylistId: String

    func loadQueuedVideos(for playlistId: String) async -> [Video]? {
        guard playlistId == expectedPlaylistId else { return nil }
        return stubbedVideos
    }
}

private func makeVideo(id: String) -> Video {
    Video(id: id, title: "Video \(id)", channelTitle: "Channel")
}

// MARK: - Tests

@Suite("PlaylistViewModel QueuedPlaylistLoader seam")
@MainActor
struct PlaylistViewModelQueueLoaderTests {

    @Test("Uses queue loader videos when loader returns non-nil")
    func usesQueueLoaderVideos() async throws {
        let queueVideos = [makeVideo(id: "aaa"), makeVideo(id: "bbb")]
        let loader = MockQueueLoader(
            stubbedVideos: queueVideos,
            expectedPlaylistId: "QUEUE_PLAYLIST"
        )
        let vm = PlaylistViewModel(
            api: MockInnerTubeAPI(),
            queueLoader: loader
        )

        vm.load(playlistId: "QUEUE_PLAYLIST")
        await vm.awaitPendingFetch()  // a 2 s polling deadline was flaky under parallel load

        #expect(vm.videos.count == 2)
        #expect(vm.videos.first?.id == "aaa")
    }

    @Test("CurrentQueuePlaylistLoader returns nil for non-queue playlist ID")
    func currentQueueLoaderRejectsNonQueueId() async {
        let loader = CurrentQueuePlaylistLoader()
        let result = await loader.loadQueuedVideos(for: "PLsomeRandomPlaylist")
        #expect(result == nil)
    }
}
