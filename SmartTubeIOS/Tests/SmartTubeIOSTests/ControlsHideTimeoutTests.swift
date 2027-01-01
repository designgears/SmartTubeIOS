import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - ControlsHideTimeoutTests (Fix #125)
//
// The setting's default only. The 1.5× landscape multiplier is inline in
// PlaybackViewModel.scheduleControlsHide() and has no test.

@Suite("Controls auto-hide timeout")
struct ControlsHideTimeoutTests {

    @Test("Default controlsHideTimeout is 4 seconds")
    func defaultTimeoutIsFourSeconds() {
        let settings = AppSettings()
        #expect(
            settings.controlsHideTimeout == 4,
            "Default controlsHideTimeout must be 4 s (mirrors Android PlayerData.controlsHideTimeoutMs)")
    }
}
