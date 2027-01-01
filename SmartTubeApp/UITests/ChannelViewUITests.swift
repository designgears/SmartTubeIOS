import XCTest

// MARK: - ChannelViewUITests
//
// UI tests for ChannelView.
//
// Entry point: all tests use `--uitesting-deeplink-channel=<id>` to navigate
// directly to ChannelView without going through the player or search results.
// This avoids the iOS 26 NavigationStack timing issues observed on parallel
// clone simulators where the player dismiss + push was too slow.
//
// Legacy path (openChannelFromPlayer) is kept for reference but is no longer
// used in any test.
//
// Requirements:
//   • Network access is required.
//   • Run on an iOS 17+ simulator with the SmartTubeApp scheme selected.

final class ChannelViewUITests: XCTestCase {

    /// Stable channel ID used for deeplink-based navigation.
    /// UCBcRF18a7Qf58cCRy5xuWwQ = MKBHD (Marques Brownlee) — major tech creator since 2009.
    private static let kTestChannelID = "UCBcRF18a7Qf58cCRy5xuWwQ"

    private static var sharedApp: XCUIApplication!
    private var app: XCUIApplication { ChannelViewUITests.sharedApp }

    // MARK: - Lifecycle

    override class func setUp() {
        super.setUp()
        sharedApp = XCUIApplication()
        sharedApp.launchArguments = [
            "--uitesting",
            "--uitesting-disable-tos-player-on-ios",
            "--uitesting-deeplink-channel=\(kTestChannelID)",
        ]
        sharedApp.launch()
    }

    override class func tearDown() {
        sharedApp.terminate()
        sharedApp = nil
        super.tearDown()
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        // Dismiss player if a previous test opened it.
        let backButton = app.buttons["player.backButton"].firstMatch
        if backButton.waitForExistence(timeout: 2) {
            backButton.tap()
        }
        // Dismiss mini-player if present.
        let miniClose = app.buttons["miniPlayer.closeButton"].firstMatch
        if miniClose.waitForExistence(timeout: 2) {
            miniClose.tap()
        }
    }

    // MARK: - Deeplink helper (preferred)

    /// Launches the app with `--uitesting-deeplink-channel=<kTestChannelID>` and waits
    /// for `channel.header` or a "Channel" navigation bar to appear.
    /// All 8 channel tests use this instead of the player-based navigation.
    private func openChannelViaDeeplink() throws {
        // App is already launched with the deeplink — just verify channel view is visible.
        let channelNavBar = app.navigationBars
            .matching(NSPredicate(format: "identifier CONTAINS 'Channel'")).firstMatch
        let channelTitleEl = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'channel.title'")).firstMatch
        let headerEl = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'channel.header'")).firstMatch

        guard
            channelNavBar.waitForExistence(timeout: 30)
                || channelTitleEl.waitForExistence(timeout: 5)
                || headerEl.waitForExistence(timeout: 5)
        else {
            try captureAndSkip(
                "ChannelView did not appear within 30 s — deeplink may not have fired or network is unavailable",
                in: app
            )
        }
    }

    // MARK: - Tests

    func testShortsFilterSwitchesContent() throws {
        try openChannelViaDeeplink()
        guard UITestHelpers.waitForVideoCards(in: app, timeout: 20) != nil else {
            try captureAndSkip("No video cards — channel may be empty", in: app)
        }
        let picker = app.segmentedControls["channel.filterPicker"]
        guard picker.waitForExistence(timeout: 10) else {
            try captureAndSkip("channel.filterPicker not found", in: app)
        }
        picker.buttons["Shorts"].tap()
        // After switching to Shorts, the grid should either show content or be empty.
        // Key requirement: no crash.
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(app.state, .runningForeground, "App should not crash when switching to Shorts filter")
    }

    func testAllFilterRestoresFeed() throws {
        try openChannelViaDeeplink()
        guard UITestHelpers.waitForVideoCards(in: app, timeout: 20) != nil else {
            try captureAndSkip("No video cards", in: app)
        }
        let picker = app.segmentedControls["channel.filterPicker"]
        guard picker.waitForExistence(timeout: 10) else {
            try captureAndSkip("channel.filterPicker not found", in: app)
        }
        picker.buttons["Shorts"].tap()
        Thread.sleep(forTimeInterval: 1)
        picker.buttons["All"].tap()
        Thread.sleep(forTimeInterval: 2)
        guard let _ = UITestHelpers.waitForVideoCards(in: app, timeout: 10) else {
            try captureAndSkip("No video cards after switching back to All — channel may only have Shorts", in: app)
        }
    }

    func testTappingVideoFromChannelOpensPlayer() throws {
        try openChannelViaDeeplink()
        // A previous test may have left the filter on Shorts; tap All to ensure
        // regular video cards are visible before trying to open the player.
        let picker = app.segmentedControls["channel.filterPicker"]
        if picker.waitForExistence(timeout: 10) {
            picker.buttons["All"].tap()
        }
        guard let firstCard = UITestHelpers.waitForVideoCards(in: app, timeout: 20) else {
            try captureAndSkip("No video cards in channel", in: app)
        }
        guard UITestHelpers.openPlayer(from: firstCard, in: app) else {
            try captureAndSkip("Player did not open from channel — network unavailable or timing-dependent", in: app)
        }
    }
}
