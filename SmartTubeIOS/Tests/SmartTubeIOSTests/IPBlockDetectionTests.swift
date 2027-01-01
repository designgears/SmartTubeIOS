import Foundation
import Testing

@testable import SmartTubeIOSCore

// MARK: - IPBlockDetectionTests
//
// The message a user sees when YouTube blocks their IP. The keywords that lead to it are inline in
// InnerTubeAPI+Player.swift and have no test.

@Suite("IP Block Error Detection")
struct IPBlockDetectionTests {

    // MARK: - APIError.ipBlocked properties

    @Test("ipBlocked errorDescription is the fixed user-facing message")
    func ipBlockedErrorDescription() {
        let error = APIError.ipBlocked("Your IP has been blocked")
        #expect(error.errorDescription?.contains("VPN") == true)
        #expect(error.errorDescription?.contains("temporarily blocking") == true)
    }
}
