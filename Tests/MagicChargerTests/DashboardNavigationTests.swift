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
        let readings = [("mouse", "Magic Mouse", 38), ("keyboard", "Magic Keyboard 1", 100)].map { id, name, charge in
            Reading(id: id, name: name, symbol: id == "mouse" ? "magicmouse" : "keyboard", percent: charge, state: .idle, sampled: Date(), evidence: "fixture")
        }
        var settings = DeviceSettings()
        settings.register(readings)
        controller.update(readings: readings, diagnostic: "", deviceSettings: settings)
        host.layoutSubtreeIfNeeded()
        let cards = descendants(host).compactMap { $0 as? NSBox }.filter { $0.identifier?.rawValue == "accessory-card" }
        XCTAssertEqual(cards.count, 2)
        let positions = try cards.map { card in
            let button = try XCTUnwrap(descendants(card).compactMap { $0 as? NSButton }.first)
            let percentage = try XCTUnwrap(descendants(card).compactMap { $0 as? NSTextField }.first { $0.stringValue.hasSuffix("%") })
            let buttonFrame = button.convert(button.bounds, to: card)
            XCTAssertEqual(card.bounds.maxX, buttonFrame.maxX, accuracy: 1)
            let numericRail = percentage.convert(percentage.alignmentRect(forFrame: percentage.bounds), to: card).maxX
            XCTAssertEqual(numericRail, card.bounds.maxX - DashboardStyle.trailingControlWidth - DashboardStyle.columnGap, accuracy: 1)
            return numericRail
        }
        XCTAssertEqual(positions.first ?? 0, positions.last ?? 100, accuracy: 1)
        window.setContentSize(NSSize(width: 360, height: 370))
        host.layoutSubtreeIfNeeded()
        let keyboard = try XCTUnwrap(descendants(host).compactMap { $0 as? NSTextField }.first { $0.stringValue == "Magic Keyboard 1" })
        let cell = try XCTUnwrap(keyboard.cell)
        XCTAssertLessThanOrEqual(cell.cellSize(forBounds: keyboard.bounds).height, cell.cellSize.height + 1)

    }

    func testSettingsMenuBarRedlinesAndMinimumVisibleItemAtNarrowAndDefaultWidth() throws {
        let action = #selector(NSApplication.terminate(_:))
        var changes: [MenuBarPreferences] = []
        let controller = ControlsWindow(target: NSApplication.shared, enable: action, test: action, updates: action,
            loginSettings: action, quit: action, preferences: MenuBarPreferences(), alerts: NotificationPreferences(),
            onChange: { changes.append($0) }, onAlertsChange: { _ in }, onLoginChange: { _ in }, notificationSettingsReader: { _ in })
        let window = try XCTUnwrap(controller.window), host = try XCTUnwrap(window.contentView)
        defer { window.close() }
        controller.show(.settings)
        let titles = ["Device icon", "Percentage", "Status emoji"]
        let switches = try titles.map { label in
            try XCTUnwrap(descendants(host).compactMap { $0 as? NSSwitch }.first { $0.accessibilityLabel() == label })
        }
        for width: CGFloat in [360, 500] {
            window.setContentSize(NSSize(width: width, height: 420))
            host.layoutSubtreeIfNeeded()
            let page = try XCTUnwrap(descendants(host).compactMap { $0 as? DashboardPage }.first { !$0.isHidden })
            let document = try XCTUnwrap(page.documentView)
            for (title, toggle) in zip(titles, switches) {
                let label = try XCTUnwrap(descendants(document).compactMap { $0 as? NSTextField }.first { $0.stringValue == title })
                XCTAssertEqual(label.convert(label.alignmentRect(forFrame: label.bounds), to: document).minX, DashboardStyle.outerInset, accuracy: 1)
                XCTAssertEqual(toggle.convert(toggle.bounds, to: document).maxX, document.bounds.width - DashboardStyle.outerInset, accuracy: 1)
            }
            XCTAssertEqual(switches[0].convert(switches[0].bounds, to: document).minX,
                switches[1].convert(switches[1].bounds, to: document).minX, accuracy: 1)
            let allToggles = descendants(document).compactMap { $0 as? NSSwitch }.filter { !$0.isHiddenOrHasHiddenAncestor }
            let regularRowPitch = DashboardStyle.rowHeight + DashboardStyle.rowGap
            func assertRowRhythm(_ rows: [NSSwitch]) {
                for (first, second) in zip(rows, rows.dropFirst()) {
                    let a = first.convert(first.bounds, to: document).midY
                    let b = second.convert(second.bounds, to: document).midY
                    XCTAssertEqual(abs(a - b), regularRowPitch, accuracy: 1)
                }
            }
            assertRowRhythm(switches)
            assertRowRhythm(allToggles.filter { AlertKind.allCases.map(\.title).contains($0.accessibilityLabel() ?? "") })

            for toggle in allToggles {
                XCTAssertEqual(toggle.convert(toggle.bounds, to: document).maxX, document.bounds.width - DashboardStyle.outerInset, accuracy: 1)
            }
            let thresholdFields = descendants(document).compactMap { $0 as? NSTextField }.filter { $0.stringValue.hasSuffix("%") && !$0.isHiddenOrHasHiddenAncestor }
            XCTAssertEqual(thresholdFields.count, 3)
            for field in thresholdFields {
                let numericRail = field.convert(field.alignmentRect(forFrame: field.bounds), to: document).maxX
                XCTAssertEqual(numericRail, document.bounds.width - DashboardStyle.outerInset - DashboardStyle.trailingControlWidth - DashboardStyle.columnGap, accuracy: 1)
            }
        }
        let initiallyOn = switches.filter { $0.state == .on }
        XCTAssertFalse(initiallyOn.isEmpty)
        for toggle in initiallyOn {
            toggle.state = .off
            XCTAssertTrue(toggle.sendAction(try XCTUnwrap(toggle.action), to: toggle.target))
        }
        XCTAssertEqual(switches.filter { $0.state == .on }.count, 1)
        XCTAssertEqual(changes.count, initiallyOn.count - 1)
        XCTAssertTrue(changes.allSatisfy(\.isValid))
    }

    func testSharedSettingsRowMeasuresItsActualContent() {
        let label = DashboardStyle.settingLabel("Automatic update checks")
        let toggle = NSSwitch()
        let row = DashboardStyle.settingRow(label: label, controls: [toggle])
        row.widthAnchor.constraint(equalToConstant: 298).isActive = true
        XCTAssertGreaterThanOrEqual(row.fittingSize.height, DashboardStyle.rowHeight)
        XCTAssertGreaterThanOrEqual(row.fittingSize.height, toggle.intrinsicContentSize.height)
        XCTAssertEqual(row.spacing, DashboardStyle.columnGap)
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
        if #available(macOS 26, *) {
            let group = try XCTUnwrap(window.toolbar?.items.compactMap { $0 as? NSToolbarItemGroup }.first)
            XCTAssertEqual(group.selectedIndex, ControlsWindow.Destination.settings.rawValue)
        } else {
            let selector = try XCTUnwrap(descendants(try XCTUnwrap(window.contentView)).compactMap { $0 as? NSSegmentedControl }.first)
            XCTAssertEqual(selector.selectedSegment, ControlsWindow.Destination.settings.rawValue)
        }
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
            if #available(macOS 26, *) {
                let group = try XCTUnwrap(window.toolbar?.items.compactMap { $0 as? NSToolbarItemGroup }.first)
                group.selectedIndex = destination.rawValue
                XCTAssertTrue(NSApp.sendAction(try XCTUnwrap(group.action), to: group.target, from: group))
            } else {
                let selector = try XCTUnwrap(descendants(host).compactMap { $0 as? NSSegmentedControl }.first)
                selector.selectedSegment = destination.rawValue
                XCTAssertTrue(selector.sendAction(try XCTUnwrap(selector.action), to: selector.target))
            }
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
