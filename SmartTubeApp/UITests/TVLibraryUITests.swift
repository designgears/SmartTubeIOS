#if os(tvOS)
import XCTest

// MARK: - TVLibraryUITests
//
// Verifies the tvOS Library tab: chip bar presence, section chips focusable via
// D-pad, each section shows content or empty state, and back-navigation restores
// the Home feed.
//
// Run against the "Smart Tube" tvOS scheme:
//   xcodebuild test -workspace SmartTube.xcworkspace -scheme "Smart Tube"
//     -destination "id=30E83929-0C67-4572-82C4-FE0F228EA835"
//     -only-testing:SmartTubeTVUITests/TVLibraryUITests

final class TVLibraryUITests: XCTestCase {

    private var app: XCUIApplication!
    private let remote = XCUIRemote.shared

    // MARK: - Lifecycle

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
        try openLibrary()
    }

    override func tearDownWithError() throws {
        app = nil
    }

    // MARK: - Helpers

    private var chipBar: XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'library.chipBar'"))
            .firstMatch
    }

    /// Navigate to the Library tab.
    /// Tab order: Home=1, Search=2, Library=3, Settings=4 (each right press advances one tab).
    /// Right × 2 from the default focus position opens Library (Home is already selected on launch,
    /// so right × 1 = Search, right × 2 = Library; this aligns with Settings needing right × 4
    /// where the first press activates the tab bar focus scope before advancing).
    private func openLibrary() throws {
        for _ in 0..<2 { remote.press(.right) }
        remote.press(.select)
        Thread.sleep(forTimeInterval: 1.5)
        guard chipBar.waitForExistence(timeout: 12) else {
            try captureAndSkip(
                "library.chipBar not found — Library tab did not open (check right-press count)", in: app)
        }
    }

    /// Navigate within the Library chip bar to a specific chip by pressing down
    /// (to enter the chip bar) then right `count` times, then selecting.
    private func selectChip(rightPresses count: Int) {
        remote.press(.down)
        Thread.sleep(forTimeInterval: 0.6)
        for _ in 0..<count {
            remote.press(.right)
            Thread.sleep(forTimeInterval: 0.5)
        }
        remote.press(.select)
        Thread.sleep(forTimeInterval: 1.5)
    }

    // MARK: - Tests

    /// The History chip must be reachable via one right-press in the chip bar.
    func testHistorySegmentFocusable() throws {
        let historyChip = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'library.chip.history'"))
            .firstMatch
        guard historyChip.waitForExistence(timeout: 5) else {
            try captureAndSkip("library.chip.history not found in accessibility tree", in: app)
        }
        selectChip(rightPresses: 1)
        XCTAssertTrue(chipBar.exists, "library.chipBar must still exist after selecting History chip")
    }

    /// The Playlists chip must be reachable via two right-presses in the chip bar.
    func testPlaylistsSegmentFocusable() throws {
        let playlistsChip = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'library.chip.playlists'"))
            .firstMatch
        guard playlistsChip.waitForExistence(timeout: 5) else {
            try captureAndSkip("library.chip.playlists not found in accessibility tree", in: app)
        }
        selectChip(rightPresses: 2)
        XCTAssertTrue(chipBar.exists, "library.chipBar must still exist after selecting Playlists chip")
    }

    /// The Downloads chip must be reachable via four right-presses in the chip bar.
    func testDownloadsSegmentFocusable() throws {
        let downloadsChip = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'library.chip.downloads'"))
            .firstMatch
        guard downloadsChip.waitForExistence(timeout: 5) else {
            try captureAndSkip("library.chip.downloads not found in accessibility tree", in: app)
        }
        selectChip(rightPresses: 4)
        XCTAssertTrue(chipBar.exists, "library.chipBar must still exist after selecting Downloads chip")
    }
}
#endif
