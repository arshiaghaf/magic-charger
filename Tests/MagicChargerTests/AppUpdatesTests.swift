import XCTest
import AppKit
import Sparkle
@testable import MagicCharger

@MainActor
private final class RecordingUpdateDriver: SPUStandardUserDriver {
    var presentations = 0
    override func showUpdateInFocus() { presentations += 1 }
}

@MainActor
private final class RecordingUpdateController: SPUStandardUpdaterController {
    let recordingDriver = RecordingUpdateDriver(hostBundle: .main, delegate: nil)
    override var userDriver: SPUStandardUserDriver { recordingDriver }
}

@MainActor
final class AppUpdatesTests: XCTestCase {
    func testOnlyDownloadableUpdatesOfferADownload() {
        func title(_ stage: SPUUserUpdateStage, info: Bool = false) -> String {
            AppUpdateAvailability(version: "2026.1228.2", stage: stage, informationOnly: info).action.title
        }
        XCTAssertEqual(title(.notDownloaded), "Download Update…")
        XCTAssertEqual(title(.downloaded), "Install Update…")
        XCTAssertEqual(title(.installing), "View Update…")
        XCTAssertEqual(title(.notDownloaded, info: true), "View Update…")
    }

    func testObserverCanAttachAfterDiscoveryAndSessionFinishClearsIt() {
        let updates = AppUpdates()
        let offer = AppUpdateAvailability(version: "2026.1228.2", stage: .notDownloaded, informationOnly: false)
        updates.offer(offer)
        var events = [AppUpdateAvailability?]()
        updates.onAvailability = { events.append($0) }
        updates.offer(offer)
        updates.standardUserDriverWillFinishUpdateSession()
        updates.standardUserDriverWillFinishUpdateSession()
        XCTAssertEqual(events, [offer, nil])
        XCTAssertTrue(updates.responds(to: NSSelectorFromString("updater:userDidMakeChoice:forUpdate:state:")))
    }

    func testAvailabilityStripFitsAndOnlyExistsForActiveOffer() throws {
        let controls = GeneralControls(target: NSApplication.shared,
            updates: #selector(NSApplication.terminate(_:)), loginSettings: #selector(NSApplication.terminate(_:)),
            onLoginChange: { _ in })
        // A non-started updater means no timer, network, or live installation.
        let controller = RecordingUpdateController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
        controls.configureUpdates(controller)
        let strip = controls.availableUpdateView
        XCTAssertTrue(strip.isHidden)
        let offer = AppUpdateAvailability(version: "2026.1228.2", stage: .notDownloaded, informationOnly: false)
        var layouts = 0
        controls.onLayoutChange = { layouts += 1 }
        controls.updateAvailability(offer)
        controls.updateAvailability(offer)
        XCTAssertFalse(strip.isHidden)
        let constraint = strip.widthAnchor.constraint(equalToConstant: 298)
        constraint.isActive = true
        defer { constraint.isActive = false }
        let h = strip.fittingSize.height
        XCTAssertGreaterThan(h, 32)
        strip.setFrameSize(NSSize(width: 298, height: h))
        strip.layoutSubtreeIfNeeded()
        func descendants(_ v: NSView) -> [NSView] { [v] + v.subviews.flatMap(descendants) }
        let children = descendants(strip)
        let action = try XCTUnwrap(children.compactMap { $0 as? NSButton }.first)
        XCTAssertEqual(action.title, "Download Update…")
        action.performClick(nil)
        XCTAssertEqual(controller.recordingDriver.presentations, 1)
        let version = try XCTUnwrap(children.compactMap { $0 as? NSTextField }.first { $0.stringValue == offer.version })
        XCTAssertEqual(version.convert(version.alignmentRect(forFrame: version.bounds), to: strip).minX, 0, accuracy: 1)
        XCTAssertEqual(action.convert(action.alignmentRect(forFrame: action.bounds), to: strip).maxX, strip.bounds.maxX, accuracy: 1)
        controls.updateAvailability(nil)
        XCTAssertTrue(strip.isHidden)
        action.performClick(nil)
        XCTAssertEqual(controller.recordingDriver.presentations, 1, "A withdrawn offer cannot start another check")
        XCTAssertEqual(layouts, 2)
    }

    func testLocalBuildWithoutUpdateConfigurationIsOffline() {
        XCTAssertFalse(AppUpdates.isConfigured(nil))
        XCTAssertFalse(AppUpdates.isConfigured(["SUFeedURL": "https://example.org/appcast.xml"]))
    }

    func testRequiresHTTPSAndCompleteEd25519PublicKey() {
        let key = Data(repeating: 0x42, count: 32).base64EncodedString()
        XCTAssertFalse(AppUpdates.isConfigured(["SUFeedURL": "http://example.org/feed", "SUPublicEDKey": key, "SURequireSignedFeed": true]))
        XCTAssertFalse(AppUpdates.isConfigured(["SUFeedURL": "https://example.org/feed", "SUPublicEDKey": "abc=", "SURequireSignedFeed": true]))
        let configuration: [String: Any] = ["SUFeedURL": "https://example.org/feed", "SUPublicEDKey": key]
        XCTAssertFalse(AppUpdates.isConfigured(configuration), "Unsigned feeds must not drive the download button")
        XCTAssertTrue(AppUpdates.isConfigured(configuration.merging(["SURequireSignedFeed": true]) { _, new in new }))
    }
}
