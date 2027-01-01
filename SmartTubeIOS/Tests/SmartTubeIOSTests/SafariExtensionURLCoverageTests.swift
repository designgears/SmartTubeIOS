import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - SafariExtensionURLCoverageTests
//
// The URL patterns in SafariExtension/manifest.json (content_scripts.matches) that
// YouTubeLinkHandlerTests doesn't already cover. Each must give a video ID, or the extension's
// smarttube://video/<id> link can't be opened.

@Suite("Safari Extension URL coverage — parity with YouTubeLinkHandler")
struct SafariExtensionURLCoverageTests {

    private static let testID = "dQw4w9WgXcQ"

    // MARK: - manifest.json pattern: *://music.youtube.com/watch*

    @Test("music.youtube.com/watch?v= is handled by YouTubeLinkHandler")
    func musicWatchURL() {
        let url = URL(string: "https://music.youtube.com/watch?v=\(Self.testID)")!
        #expect(YouTubeLinkHandler.videoID(from: url) == Self.testID)
    }

    // MARK: - Negative: non-intercepted YouTube pages must not produce false positives

    @Test("youtube.com home page is NOT intercepted (not a match pattern)")
    func homePageReturnsNil() {
        let url = URL(string: "https://www.youtube.com/")!
        #expect(YouTubeLinkHandler.videoID(from: url) == nil)
    }
}
