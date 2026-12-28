import AppKit
import XCTest
@testable import MagicCharger

@MainActor
final class DashboardNavigationTests: XCTestCase {
    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }

    func testNavigationPreservesDeviceIdentityScrollPositionAndWindowSize() throws {
        let app = NSApplication.shared
        let action = #selector(NSApplication.terminate(_:))
        let controller = ControlsWindow(target: app, enable: action, test: action, updates: action,
            loginSettings: action, quit: action, preferences: MenuBarPreferences(), alerts: NotificationPreferences(),
            onChange: { _ in }, onAlertsChange: { _ in }, onLoginChange: { _ in }, notificationSettingsReader: { _ in })
        let window = try XCTUnwrap(controller.window)
        defer { window.close() }
        let host = try XCTUnwrap(window.contentView)
        let selector = try XCTUnwrap(descendants(host).compactMap { $0 as? NSSegmentedControl }.first)
        let readings = (0..<10).map { index in
            Reading(id: "fixture-\(index)", name: "Magic Keyboard \(index)", symbol: "keyboard",
                percent: 40 + index, state: .charging, sampled: Date(), evidence: "fixture")
        }
        controller.update(readings: readings, diagnostic: "")
        window.setContentSize(NSSize(width: 360, height: 300))
        let pages = descendants(host).compactMap { $0 as? DashboardPage }
        let devices = try XCTUnwrap(pages.first { !$0.isHidden })
        let settings = try XCTUnwrap(pages.first { $0.isHidden })
        let first = try XCTUnwrap(descendants(devices).first { $0.identifier?.rawValue == "accessory-card" })
        devices.contentView.scroll(to: NSPoint(x: 0, y: 120))
        devices.reflectScrolledClipView(devices.contentView)
        let origin = devices.contentView.bounds.origin
        XCTAssertGreaterThan(origin.y, 0)
        func select(_ destination: ControlsWindow.Destination) throws {
            selector.selectedSegment = destination.rawValue
            XCTAssertTrue(selector.sendAction(try XCTUnwrap(selector.action), to: selector.target))
        }
        try select(.settings)
        XCTAssertTrue(devices.isHidden)
        XCTAssertFalse(settings.isHidden)
        XCTAssertEqual(settings.contentView.bounds.minY, 0, accuracy: 1)
        controller.update(readings: Array(readings.reversed()), diagnostic: "")
        try select(.accessories)
        XCTAssertEqual(devices.contentView.bounds.origin, origin)
        XCTAssertTrue(descendants(devices).contains { $0 === first })
        XCTAssertEqual(window.contentLayoutRect.size, NSSize(width: 360, height: 300))
        XCTAssertFalse(window.isVisible)
    }
}
