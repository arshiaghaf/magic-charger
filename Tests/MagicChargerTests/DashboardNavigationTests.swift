import AppKit
import Sparkle
import XCTest
@testable import MagicCharger

@MainActor
final class DashboardNavigationTests: XCTestCase {
    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }

    func testEmptyAccessoriesAreCenteredInTheCurrentViewport() throws {
        let action = #selector(NSApplication.terminate(_:))
        let controller = ControlsWindow(target: NSApplication.shared, enable: action, test: action, updates: action,
            loginSettings: action, quit: action, preferences: MenuBarPreferences(), alerts: NotificationPreferences(),
            onChange: { _ in }, onAlertsChange: { _ in }, onLoginChange: { _ in }, notificationSettingsReader: { _ in })
        let window = try XCTUnwrap(controller.window), host = try XCTUnwrap(window.contentView)
        defer { window.close() }
        controller.update(readings: [], diagnostic: "")
        for height: CGFloat in [370, 520] {
            window.setContentSize(NSSize(width: 500, height: height))
            host.layoutSubtreeIfNeeded()
            let page = try XCTUnwrap(descendants(host).compactMap { $0 as? DashboardPage }.first { !$0.isHidden })
            let caption = try XCTUnwrap(descendants(page).compactMap { $0 as? NSTextField }.first { $0.stringValue == "No Magic accessories detected" })
            XCTAssertEqual(page.bounds.midY, caption.convert(caption.bounds, to: page).midY, accuracy: 17)
        }
    }

    func testPercentageAndMuteUseStableTrailingColumnsForDifferentAccessoryNames() throws {
        let action = #selector(NSApplication.terminate(_:))
        let controller = ControlsWindow(target: NSApplication.shared, enable: action, test: action, updates: action,
            loginSettings: action, quit: action, preferences: MenuBarPreferences(), alerts: NotificationPreferences(),
            onChange: { _ in }, onAlertsChange: { _ in }, onLoginChange: { _ in }, notificationSettingsReader: { _ in })
        let window = try XCTUnwrap(controller.window), host = try XCTUnwrap(window.contentView)
        defer { window.close() }
        let readings = [("mouse", "Magic Mouse", 38), ("keyboard", "Magic Keyboard", 100)].map { id, name, charge in
            Reading(id: id, name: name, symbol: "keyboard", percent: charge, state: .idle, sampled: Date(), evidence: "fixture")
        }
        controller.update(readings: readings, diagnostic: "", deviceSettings: DeviceSettings())
        host.layoutSubtreeIfNeeded()
        let cards = descendants(host).compactMap { $0 as? NSBox }.filter { $0.identifier?.rawValue == "accessory-card" }
        XCTAssertEqual(cards.count, 2)
        let positions = try cards.map { card in
            let button = try XCTUnwrap(descendants(card).compactMap { $0 as? NSButton }.first)
            let percentage = try XCTUnwrap(descendants(card).compactMap { $0 as? NSTextField }.first { $0.stringValue.hasSuffix("%") })
            let buttonFrame = button.convert(button.bounds, to: card)
            XCTAssertLessThan(card.bounds.maxX - buttonFrame.maxX, 20)
            return percentage.convert(percentage.bounds, to: card).maxX
        }
        XCTAssertEqual(positions.first ?? 0, positions.last ?? 100, accuracy: 1)
    }

    func testSettingsSurfaceMeasuresItsActualContentAndInsets() {
        let label = NSTextField(wrappingLabelWithString: "Download a new version of Magic Charger")
        let button = NSButton(title: "Download Update", target: nil, action: nil)
        let row = NSStackView(views: [label, button])
        row.orientation = .vertical; row.alignment = .leading
        let group = DashboardStyle.group([row])
        group.widthAnchor.constraint(equalToConstant: 298).isActive = true
        XCTAssertGreaterThanOrEqual(group.fittingSize.height, label.intrinsicContentSize.height + button.intrinsicContentSize.height + 28)
    }

    func testAvailableUpdateIsPinnedAcrossDestinationsAndDisappearsWithoutResizingWindow() throws {
        let action = #selector(NSApplication.terminate(_:))
        let controller = ControlsWindow(target: NSApplication.shared, enable: action, test: action, updates: action,
            loginSettings: action, quit: action, preferences: MenuBarPreferences(), alerts: NotificationPreferences(),
            onChange: { _ in }, onAlertsChange: { _ in }, onLoginChange: { _ in }, notificationSettingsReader: { _ in })
        let window = try XCTUnwrap(controller.window), host = try XCTUnwrap(window.contentView)
        defer { window.close() }
        window.setContentSize(NSSize(width: 360, height: 300))
        let devices = try XCTUnwrap(descendants(host).compactMap { $0 as? DashboardPage }.first { !$0.isHidden })
        let heightBeforeOffer = devices.bounds.height
        controller.updateAvailability(AppUpdateAvailability(version: "2026.1228.3", stage: .notDownloaded, informationOnly: false))
        for page in [ControlsWindow.Destination.accessories, .settings] {
            controller.show(page)
            let button = try XCTUnwrap(descendants(host).compactMap { $0 as? NSButton }.first { $0.title == "Download Update…" })
            XCTAssertFalse(button.isHiddenOrHasHiddenAncestor)
            let scroll = try XCTUnwrap(descendants(host).compactMap { $0 as? DashboardPage }.first { !$0.isHidden })
            let actionFrame = button.convert(button.bounds, to: host)
            XCTAssertGreaterThan(actionFrame.height, 12)
            XCTAssertTrue(host.bounds.contains(actionFrame))
            XCTAssertGreaterThanOrEqual(actionFrame.minY, scroll.convert(scroll.bounds, to: host).maxY)
        }
        controller.updateAvailability(nil)
        controller.show(.accessories)
        XCTAssertEqual(window.contentLayoutRect.size, NSSize(width: 360, height: 300))
        XCTAssertEqual(devices.bounds.height, heightBeforeOffer, accuracy: 1)
        XCTAssertFalse(descendants(host).compactMap { $0 as? NSButton }.contains { !$0.isHiddenOrHasHiddenAncestor && $0.title == "Download Update…" })
    }

    private final class Actions: NSObject {
        var quitCount = 0
        @objc func quitAction() { quitCount += 1 }
    }

    func testDashboardShortcutsWorkFromAccessoriesWithoutTerminatingTestProcess() throws {
        _ = NSApplication.shared
        let actions = Actions()
        let action = #selector(Actions.quitAction)
        let controller = ControlsWindow(target: actions, enable: action, test: action, updates: action,
            loginSettings: action, quit: action, preferences: MenuBarPreferences(), alerts: NotificationPreferences(),
            onChange: { _ in }, onAlertsChange: { _ in }, onLoginChange: { _ in }, notificationSettingsReader: { _ in })
        let window = try XCTUnwrap(controller.window)
        defer { window.close() }
        func pressCommand(_ character: String) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
                timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: character,
                charactersIgnoringModifiers: character, isARepeat: false, keyCode: 0))
            XCTAssertTrue(window.performKeyEquivalent(with: event))
        }
        try pressCommand("q")
        XCTAssertEqual(actions.quitCount, 1)
        try pressCommand(",")
        let selector = try XCTUnwrap(descendants(try XCTUnwrap(window.contentView)).compactMap { $0 as? NSSegmentedControl }.first)
        XCTAssertEqual(selector.selectedSegment, ControlsWindow.Destination.settings.rawValue)
    }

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
