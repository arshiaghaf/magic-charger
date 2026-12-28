import AppKit
import XCTest
@testable import MagicCharger

@MainActor
final class DashboardDeviceLayoutAuditTests: XCTestCase {
    func testNarrowAccessoriesAcrossThemesAndTelemetryStates() throws {
        let app = NSApplication.shared
        let action = #selector(NSApplication.terminate(_:))
        let controller = ControlsWindow(target: app, enable: action, test: action, updates: action,
            loginSettings: action, quit: action, preferences: MenuBarPreferences(), alerts: NotificationPreferences(),
            onChange: { _ in }, onAlertsChange: { _ in }, onLoginChange: { _ in }, notificationSettingsReader: { _ in })
        let window = try XCTUnwrap(controller.window), host = try XCTUnwrap(window.contentView)
        defer { window.close() }
        window.setContentSize(NSSize(width: 360, height: 300))
        let readings = [
            Reading(id: "fixture-keyboard", name: String(repeating: "Ö", count: 120), symbol: "keyboard",
                    percent: 100, state: .unknown, sampled: Date(), evidence: "fixture", fullChargeEvidence: true),
            Reading(id: "fixture-mouse", name: "Magic Mouse", symbol: "magicmouse",
                    percent: 79, state: .charging, sampled: Date(), evidence: "fixture")
        ]
        var settings = DeviceSettings()
        settings.register(readings)
        func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            window.appearance = NSAppearance(named: appearance)
            controller.update(readings: readings, diagnostic: "", deviceSettings: settings)
            host.layoutSubtreeIfNeeded()
            let page = try XCTUnwrap(descendants(host).compactMap { $0 as? DashboardPage }.first { !$0.isHidden })
            let document = try XCTUnwrap(page.documentView)
            let cards = descendants(document).filter { $0.identifier?.rawValue == "accessory-card" }
            XCTAssertEqual(cards.count, 2)
            for card in cards {
                for control in descendants(card).compactMap({ $0 as? NSControl }) where !control.isHiddenOrHasHiddenAncestor {
                    let frame = control.convert(control.bounds, to: card)
                    XCTAssertGreaterThanOrEqual(frame.minX, 0, "\(control)")
                    XCTAssertLessThanOrEqual(frame.maxX, card.bounds.maxX + 1, "\(control)")
                    XCTAssertGreaterThanOrEqual(frame.minY, 0, "\(control)")
                    XCTAssertLessThanOrEqual(frame.maxY, card.bounds.maxY + 1, "\(control)")
                    if let field = control as? NSTextField, field.cell?.wraps == true {
                        XCTAssertLessThanOrEqual(field.cell!.cellSize(forBounds: field.bounds).height, field.bounds.height + 1, "\(field.stringValue)")
                    }
                }
            }
            controller.update(readings: readings, diagnostic: "", deviceSettings: settings, collectionMessage: "Temporarily unavailable")
            XCTAssertEqual(descendants(document).filter { $0.identifier?.rawValue == "accessory-card" }.count, 2)
            controller.update(readings: [], diagnostic: "", deviceSettings: settings)
            XCTAssertEqual(descendants(document).filter { $0.identifier?.rawValue == "accessory-card" }.count, 0)
            XCTAssertEqual(window.contentLayoutRect.size, NSSize(width: 360, height: 300))
        }
    }
}
