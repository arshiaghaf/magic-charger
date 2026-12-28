import XCTest
import AppKit
import UserNotifications
@testable import MagicCharger

final class NotificationReadinessTests: XCTestCase {
    private func policy(_ authorization: UNAuthorizationStatus = .authorized, alerts: UNNotificationSetting = .enabled,
                        style: UNAlertStyle = .banner, center: UNNotificationSetting = .enabled,
                        sound: UNNotificationSetting = .enabled, scheduled: UNNotificationSetting = .disabled) -> NotificationReadiness {
        NotificationReadiness(authorization: authorization, alerts: alerts, style: style,
            notificationCenter: center, sound: sound, scheduledDelivery: scheduled)
    }

    func testQuietAndBannerOffDoNotClaimBannersAreReady() {
        XCTAssertEqual(policy(.provisional).summary, "Quiet delivery is on. Banners are off.")
        XCTAssertTrue(policy(.provisional).canSubmit)
        XCTAssertEqual(policy(alerts: .disabled).summary, "Banners and alerts are off in macOS.")
        XCTAssertEqual(policy(style: .none).summary, "Banners and alerts are off in macOS.")
        XCTAssertEqual(policy(alerts: .notSupported).summary, "Banner and alert availability is unknown.")
        XCTAssertEqual(policy(style: .alert).summary, "Alerts enabled in macOS.")
    }

    func testSoundAndCenterAreIndependentAndFocusIsNeverPromisedAway() {
        let readiness = policy(center: .disabled, sound: .disabled, scheduled: .enabled)
        XCTAssertEqual(readiness.summary, "Banners enabled in macOS.")
        XCTAssertTrue(readiness.detail.contains("Notification Center: off · Sound: off"))
        XCTAssertTrue(readiness.detail.contains("Scheduled delivery may delay alerts"))
        XCTAssertTrue(readiness.detail.contains("Focus and screen sharing may suppress presentation"))
    }

    func testNoPermissionDisablesSubmissionAndSeparatesFirstRequest() {
        XCTAssertFalse(policy(.denied).canSubmit)
        XCTAssertFalse(policy(.denied).needsPermission)
        XCTAssertFalse(policy(.notDetermined).canSubmit)
        XCTAssertTrue(policy(.notDetermined).needsPermission)
    }

    @MainActor func testControlsKeepSubmissionSeparateFromVisibleDelivery() {
        let controls = NotificationControls(target: NSApplication.shared, enable: #selector(NSApplication.terminate(_:)),
            test: #selector(NSApplication.terminate(_:)), alerts: NotificationPreferences(), onAlertsChange: { _ in }, readSettings: { _ in })
        controls.apply(policy(.provisional, sound: .disabled))
        controls.showFeedback(.testSubmitted)
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let all = descendants(controls.view)
        XCTAssertTrue(all.compactMap { $0 as? NSTextField }.contains { $0.stringValue.contains("Submission does not confirm a banner or sound") })
        XCTAssertEqual(all.compactMap { $0 as? NSButton }.first { $0.title == "Send Test" }?.isEnabled, true)
        controls.apply(policy(.denied))
        XCTAssertEqual(all.compactMap { $0 as? NSButton }.first { $0.title == "Send Test" }?.isEnabled, false)
    }

    @MainActor func testAlertRowsHaveAccessibleThresholdsAndIndependentValues() throws {
        var changed: NotificationPreferences?
        let saved = NotificationPreferences(started: false, soon: true, target: false, full: true)
        let controls = NotificationControls(target: NSApplication.shared, enable: #selector(NSApplication.terminate(_:)),
            test: #selector(NSApplication.terminate(_:)), alerts: saved, onAlertsChange: { changed = $0 }, readSettings: { _ in })
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let switches = descendants(controls.view).compactMap { $0 as? NSSwitch }
        XCTAssertEqual(switches.compactMap { $0.accessibilityLabel() }, AlertKind.allCases.map(\.title))
        XCTAssertEqual(switches.map { $0.state }, [.off, .on, .off, .on])
        let target = try XCTUnwrap(switches.first { $0.accessibilityLabel() == AlertKind.target.title })
        target.state = .on
        XCTAssertTrue(target.sendAction(target.action, to: target.target))
        XCTAssertEqual(changed, NotificationPreferences(started: false, soon: true, target: true, full: true))
        controls.apply(policy(.denied))
        XCTAssertTrue(switches.allSatisfy(\.isEnabled), "Preferences should remain editable without permission.")
    }

    @MainActor func testFeedbackShowsTheSpecificNextStepWithoutWaitingForTelemetry() throws {
        let controls = NotificationControls(target: NSApplication.shared, enable: #selector(NSApplication.terminate(_:)),
            test: #selector(NSApplication.terminate(_:)), alerts: NotificationPreferences(), onAlertsChange: { _ in })
        let label = try XCTUnwrap(controls.view.arrangedSubviews.last as? NSTextField)
        var layouts = 0
        controls.onLayoutChange = { layouts += 1 }
        controls.showFeedback(.testNeedsPermission)
        XCTAssertFalse(label.isHidden)
        XCTAssertTrue(label.stringValue.contains("Enable Notifications"))
        controls.showFeedback(.permissionFailed)
        XCTAssertTrue(label.stringValue.contains("permission request failed"))
        controls.showFeedback(.permissionFailed)
        XCTAssertEqual(layouts, 2)
        controls.showFeedback(.automaticSubmitted)
        XCTAssertTrue(label.isHidden)
        XCTAssertEqual(controls.lastFeedback, .automaticSubmitted)
        controls.showFeedback(.automaticFailed)
        XCTAssertFalse(label.isHidden)
        XCTAssertTrue(label.stringValue.contains("Automatic notification submission failed"))
        controls.showFeedback(nil)
        XCTAssertTrue(label.isHidden)
    }

    @MainActor func testPolicyRefreshIsNotPolledAndOlderRepliesCannotOverwriteNewerPolicy() async {
        var replies: [NotificationReadiness.Completion] = []
        let controls = NotificationControls(target: NSApplication.shared, enable: #selector(NSApplication.terminate(_:)),
            test: #selector(NSApplication.terminate(_:)), alerts: NotificationPreferences(), onAlertsChange: { _ in },
            readSettings: { replies.append($0) })
        controls.refreshSettings()
        controls.showFeedback(.permissionFailed)
        controls.showFeedback(.testNeedsPermission)
        XCTAssertEqual(replies.count, 1, "Feedback must not poll notification settings")
        controls.refreshSettings()
        XCTAssertEqual(replies.count, 2)
        let applied = expectation(description: "Newest policy applied")
        controls.onLayoutChange = { applied.fulfill() }
        replies[1](policy(.denied))
        replies[0](policy())
        await fulfillment(of: [applied], timeout: 1)
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        let buttons = descendants(controls.view).compactMap { $0 as? NSButton }
        XCTAssertEqual(buttons.first { $0.title == "Send Test" }?.isEnabled, false)
        XCTAssertTrue(controls.readiness?.diagnostic.contains("authorization=denied") == true)
    }

    @MainActor func testDefaultReaderUsesOnlyTheTargetsExplicitPolicySource() async {
        final class PolicyTarget: NSObject, NotificationSettingsReading {
            let readiness: NotificationReadiness
            var reads = 0
            init(_ readiness: NotificationReadiness) { self.readiness = readiness }
            func readNotificationReadiness(_ completion: @escaping NotificationReadiness.Completion) {
                reads += 1; completion(readiness)
            }
        }
        let target = PolicyTarget(policy(.denied))
        let controls = NotificationControls(target: target, enable: #selector(NSApplication.terminate(_:)),
            test: #selector(NSApplication.terminate(_:)), alerts: NotificationPreferences(), onAlertsChange: { _ in })
        let applied = expectation(description: "Explicit policy source applied")
        controls.onLayoutChange = { applied.fulfill() }
        controls.refreshSettings()
        XCTAssertEqual(target.reads, 1)
        await fulfillment(of: [applied], timeout: 1)
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        XCTAssertEqual(descendants(controls.view).compactMap { $0 as? NSButton }.first { $0.title == "Send Test" }?.isEnabled, false)
    }

}
