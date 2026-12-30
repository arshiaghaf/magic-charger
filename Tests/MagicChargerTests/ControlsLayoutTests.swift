import XCTest
import AppKit
import ServiceManagement
@testable import MagicCharger

@MainActor
final class ControlsLayoutTests: XCTestCase {
    func testDefaultAndCustomNavigationHeights() throws {
        let action = #selector(NSApplication.terminate(_:))
        let controller = ControlsWindow(target: NSApplication.shared, enable: action, test: action,
            updates: action, loginSettings: action, quit: action, preferences: MenuBarPreferences(),
            alerts: NotificationPreferences(), onChange: { _ in }, onAlertsChange: { _ in }, onLoginChange: { _ in })
        let window = try XCTUnwrap(controller.window)
        defer { window.close() }
        let initial = window.frame
        controller.show(.settings)
        if let visible = window.screen?.visibleFrame, initial.minY - visible.minY > 180 {
            XCTAssertGreaterThan(window.frame.height, initial.height)
            XCTAssertGreaterThanOrEqual(window.frame.minY, visible.minY)
        }
        XCTAssertEqual(window.frame.maxY, initial.maxY, accuracy: 1)
        controller.show(.accessories)
        XCTAssertEqual(window.frame.size, initial.size)
        let readings = ["keyboard", "magicmouse"].map {
            Reading(id: $0, name: $0, symbol: $0, percent: 99, state: .idle, sampled: Date(), evidence: "fixture")
        }
        var devices = DeviceSettings()
        devices.register(readings)
        controller.update(readings: readings, diagnostic: "", deviceSettings: devices)
        controller.notifications.apply(NotificationReadiness(authorization: .notDetermined, alerts: .disabled,
            style: .none, notificationCenter: .disabled, sound: .disabled, scheduledDelivery: .disabled))
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        for size in [NSSize(width: 360, height: 300), NSSize(width: 500, height: 340), NSSize(width: 540, height: 500)] {
            window.setContentSize(size)
            let custom = window.frame.size
            for destination in [ControlsWindow.Destination.settings, .accessories] {
                controller.show(destination)
                let host = try XCTUnwrap(window.contentView)
                let page = try XCTUnwrap(descendants(host).compactMap { $0 as? DashboardPage }.first { !$0.isHidden })
                let doc = try XCTUnwrap(page.documentView)
                let navigationHeight: CGFloat
                if #available(macOS 26, *) {
                    navigationHeight = 0
                } else {
                    let selector = try XCTUnwrap(descendants(host).first { $0 is NSSegmentedControl })
                    navigationHeight = try XCTUnwrap(selector.superview).frame.height
                }
                XCTAssertEqual(page.contentSize.height, size.height - navigationHeight, accuracy: 1)
                XCTAssertEqual(window.frame.size, custom)
                for control in descendants(doc).compactMap({ $0 as? NSControl }) where !control.isHiddenOrHasHiddenAncestor {
                    let rect = control.convert(control.bounds, to: doc)
                    XCTAssertGreaterThanOrEqual(rect.minX, -1)
                    XCTAssertLessThanOrEqual(rect.maxX, doc.bounds.maxX + 1)
                }
            }
        }
    }

    func testNarrowWindowWithLargerTextKeepsContentInsideScrollableDocumentAndPreservesUserSize() throws {
        let application = NSApplication.shared
        let controller = ControlsWindow(target: application, enable: #selector(NSApplication.terminate(_:)),
            test: #selector(NSApplication.terminate(_:)), updates: #selector(NSApplication.terminate(_:)),
            loginSettings: #selector(NSApplication.terminate(_:)), quit: #selector(NSApplication.terminate(_:)),
            preferences: MenuBarPreferences(), alerts: NotificationPreferences(),
            onChange: { _ in }, onAlertsChange: { _ in }, onLoginChange: { _ in })
        let reading = Reading(id: "SIMULATED-LAYOUT", name: "Magic Keyboard with an intentionally long display label", symbol: "keyboard",
            percent: 100, state: .unknown, sampled: Date(), evidence: "SIMULATED", fullChargeEvidence: true)
        controller.update(readings: [reading], diagnostic: "SIMULATED")
        controller.notifications.apply(NotificationReadiness(authorization: .notDetermined, alerts: .disabled,
            style: .none, notificationCenter: .disabled, sound: .disabled, scheduledDelivery: .disabled))
        controller.notifications.showFeedback(.testSubmitted)
        controller.updateLogin(status: .requiresApproval)
        let window = try XCTUnwrap(controller.window)
        let content = try XCTUnwrap(window.contentView)
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        for control in descendants(content).compactMap({ $0 as? NSControl }) { control.font = .systemFont(ofSize: 22) }
        controller.show(.settings)
        window.setContentSize(NSSize(width: 360, height: 400))
        controller.update(readings: [reading], diagnostic: "SIMULATED")
        content.layoutSubtreeIfNeeded()
        XCTAssertEqual(window.contentLayoutRect.width, 360)
        XCTAssertEqual(window.contentLayoutRect.height, 400)
        let scroll = try XCTUnwrap(descendants(content).compactMap { $0 as? NSScrollView }.first { !$0.isHiddenOrHasHiddenAncestor })
        let document = try XCTUnwrap(scroll.documentView)
        XCTAssertGreaterThan(document.frame.height, scroll.contentSize.height)
        for control in descendants(document).compactMap({ $0 as? NSControl }) where !control.isHiddenOrHasHiddenAncestor {
            let frame = control.convert(control.bounds, to: document)
            XCTAssertGreaterThanOrEqual(frame.minX, 0, "\(control)")
            XCTAssertLessThanOrEqual(frame.maxX, document.bounds.width + 1, "\(control)")
            if let field = control as? NSTextField, field.cell?.wraps == true {
                XCTAssertLessThanOrEqual(field.cell!.cellSize(forBounds: field.bounds).height, field.bounds.height + 1, "\(field.stringValue)")
            }
        }
        let switches = descendants(document).compactMap { $0 as? NSSwitch }
        let first = try XCTUnwrap(switches.first { $0.accessibilityLabel() == "Device icon" })
        var keyView: NSView? = first
        var keyTitles: [String] = []
        var visited = Set<ObjectIdentifier>()
        while let current = keyView, visited.insert(ObjectIdentifier(current)).inserted {
            if !current.isHiddenOrHasHiddenAncestor {
                if let button = current as? NSButton { keyTitles.append(button.title) }
                if let toggle = current as? NSSwitch, let label = toggle.accessibilityLabel() { keyTitles.append(label) }
            }
            keyView = current.nextKeyView
        }
        XCTAssertEqual(Array(keyTitles.prefix(7)), ["Device icon", "Percentage", "Status emoji"] + AlertKind.allCases.map(\.title))
        XCTAssertFalse(window.isVisible)
        window.close()
    }

}
