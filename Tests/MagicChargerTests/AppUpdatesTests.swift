import XCTest
@testable import MagicCharger

@MainActor
final class AppUpdatesTests: XCTestCase {
    func testLocalBuildWithoutUpdateConfigurationIsOffline() {
        XCTAssertFalse(AppUpdates.isConfigured(nil))
        XCTAssertFalse(AppUpdates.isConfigured(["SUFeedURL": "https://example.org/appcast.xml"]))
    }

    func testRequiresHTTPSAndCompleteEd25519PublicKey() {
        let key = Data(repeating: 0x42, count: 32).base64EncodedString()
        XCTAssertFalse(AppUpdates.isConfigured(["SUFeedURL": "http://example.org/feed", "SUPublicEDKey": key]))
        XCTAssertFalse(AppUpdates.isConfigured(["SUFeedURL": "https://example.org/feed", "SUPublicEDKey": "abc="]))
        XCTAssertTrue(AppUpdates.isConfigured(["SUFeedURL": "https://example.org/feed", "SUPublicEDKey": key]))
    }
}
