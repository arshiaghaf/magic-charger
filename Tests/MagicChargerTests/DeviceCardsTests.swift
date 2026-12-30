import XCTest
import AppKit
@testable import MagicCharger

@MainActor
final class DeviceCardsTests: XCTestCase {
    private func reading(_ id: String, name: String = "Magic Mouse", percent: Int? = 79, state: Charging = .charging) -> Reading {
        Reading(id: id, name: name, symbol: "magicmouse", percent: percent, state: state, sampled: Date(), evidence: "SIMULATED")
    }
    private func descendants(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(descendants) }
    private func boxes(_ cards: DeviceCards) -> [NSBox] { cards.view.arrangedSubviews.compactMap { $0 as? NSBox } }

    func testHoverFadeReversesFromCurrentIntensity() throws {
        guard ProcessInfo.processInfo.environment["MAGIC_CHARGER_TEST_HOVER"] == "1",
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            throw XCTSkip("Requires an active display with motion enabled")
        }
        let window = NSWindow(contentRect: NSRect(x: 30, y: 30, width: 40, height: 40),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        window.alphaValue = 0.05
        window.orderFrontRegardless()
        defer { window.close() }
        let view = try XCTUnwrap(window.contentView)
        var samples: [CGFloat] = []
        let fade = HoverFade { samples.append($0) }
        defer { fade.finish() }
        func advance(until condition: () -> Bool) {
            let deadline = Date().addingTimeInterval(1)
            while !condition(), Date() < deadline {
                RunLoop.main.run(until: Date().addingTimeInterval(0.005))
            }
        }
        fade.set(true, in: view)
        advance { fade.value > 0.25 }
        let partial = fade.value
        XCTAssertGreaterThan(partial, 0)
        XCTAssertLessThan(partial, 1)
        fade.set(false, in: view)
        XCTAssertEqual(fade.value, partial)
        samples.removeAll()
        advance { fade.value == 0 }
        XCTAssertEqual(fade.value, 0)
        XCTAssertTrue(samples.contains { $0 > 0 && $0 < partial })
        XCTAssertEqual(samples, samples.sorted(by: >))
    }

    func testDeviceHoverIsLocalAndClearsOnExitAndHide() throws {
        let cards = DeviceCards(announce: { _ in })
        cards.update([reading("a"), reading("b")], settings: DeviceSettings())
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 436, height: 188),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = cards.view
        cards.view.layoutSubtreeIfNeeded()
        let rows = boxes(cards)
        let row = try XCTUnwrap(rows.first)
        XCTAssertTrue(row.trackingAreas.contains { $0.options.contains([.inVisibleRect, .mouseEnteredAndExited]) })
        func sample(_ box: NSBox) throws -> NSColor {
            let rect = NSRect(x: box.bounds.midX, y: 5, width: 2, height: 2)
            let bitmap = try XCTUnwrap(box.bitmapImageRepForCachingDisplay(in: rect))
            box.cacheDisplay(in: rect, to: bitmap)
            return try XCTUnwrap(bitmap.colorAt(x: 0, y: 0))
        }
        let event = NSEvent()
        for theme in [NSAppearance.Name.aqua, .darkAqua] {
            window.appearance = NSAppearance(named: theme)
            let idle = try sample(row)
            let neighbor = try sample(rows[1])
            row.mouseEntered(with: event)
            XCTAssertNotEqual(try sample(row), idle)
            XCTAssertEqual(try sample(rows[1]), neighbor)
            row.mouseExited(with: event)
            XCTAssertEqual(try sample(row), idle)
            row.mouseEntered(with: event)
            cards.view.isHidden = true
            cards.view.isHidden = false
            XCTAssertEqual(try sample(row), idle)
        }
    }

    func testFirstSuccessfulReadReplacesCheckingAndHiddenPagesDoNotAnnounceTelemetry() {
        var announcements: [String] = []
        let cards = DeviceCards(announce: { announcements.append($0) }, isActive: { _ in true })
        func visibleText() -> [String] {
            descendants(cards.view).compactMap { $0 as? NSTextField }.filter { !$0.isHiddenOrHasHiddenAncestor }.map(\.stringValue)
        }
        XCTAssertEqual(visibleText(), ["Checking accessories…"])
        cards.update([])
        XCTAssertTrue(visibleText().contains("No Magic accessories detected"))
        XCTAssertFalse(visibleText().contains("Checking accessories…"))
        cards.view.isHidden = true
        cards.update([reading("one")])
        XCTAssertTrue(announcements.isEmpty)
    }

    func testExpiredSampleClearsChargingIndicatorAndStatus() throws {
        let cards = DeviceCards(announce: { _ in })
        cards.update([reading("mouse")])
        let row = try XCTUnwrap(boxes(cards).first)
        let stale = Reading(id: "mouse", name: "Magic Mouse", symbol: "magicmouse", percent: 79,
                            state: .charging, sampled: Date().addingTimeInterval(-100), evidence: "SIMULATED")
        cards.update([stale])
        let fields = descendants(row).compactMap { $0 as? NSTextField }
        XCTAssertEqual(fields.first?.stringValue, "Magic Mouse")
        XCTAssertEqual(fields.first { $0.stringValue == "79%" }?.accessibilityLabel(), "79 percent, Charging state unknown")
    }

    func testOnlyVisibleChangesNeedWindowLayout() {
        let cards = DeviceCards(announce: { _ in })
        XCTAssertTrue(cards.update([]))
        XCTAssertFalse(cards.update([]))
        XCTAssertTrue(cards.update([reading("a"), reading("b")]))
        XCTAssertFalse(cards.update([reading("b"), reading("a")]), "New timestamps and input order do not affect layout")
        XCTAssertTrue(cards.update([reading("a", percent: 100), reading("b")]))
        XCTAssertTrue(cards.update([reading("a", percent: 100, state: .unknown), reading("b")]))
        XCTAssertTrue(cards.update([reading("b")]))
        XCTAssertTrue(cards.update([reading("b", name: "New label")]))
        XCTAssertTrue(cards.update([reading("b")], settings: DeviceSettings()))
        XCTAssertFalse(cards.update([reading("b")], settings: DeviceSettings()))
        XCTAssertTrue(cards.update([reading("b")]))
        XCTAssertTrue(cards.update([], collectionMessage: "Unavailable"))
        XCTAssertFalse(cards.update([], collectionMessage: "Unavailable"))
        XCTAssertTrue(cards.update([]))
    }

    func testPercentageAndStateUpdatesPreserveCardAndAccessibleElementsByIdentity() throws {
        let cards = DeviceCards(announce: { _ in })
        cards.update([reading("SIMULATED-A")])
        let card = try XCTUnwrap(boxes(cards).first)
        let labels = descendants(card).compactMap { $0 as? NSTextField }
        cards.update([reading("SIMULATED-A", percent: 80, state: .idle)])
        XCTAssertTrue(boxes(cards).first === card)
        let updated = descendants(card).compactMap { $0 as? NSTextField }
        XCTAssertEqual(labels.map(ObjectIdentifier.init), updated.map(ObjectIdentifier.init))
        XCTAssertEqual(updated.filter { !$0.isHidden }.map(\.stringValue), ["Magic Mouse", "80%"])
        XCTAssertEqual(updated.first { $0.stringValue == "80%" }?.accessibilityLabel(), "80 percent, Not charging")
    }

    func testSameNameDevicesKeepTheirCardsAndOrderAcrossReorderedSamplesAndLabelChanges() throws {
        let cards = DeviceCards(announce: { _ in })
        cards.update([reading("SIMULATED-B"), reading("SIMULATED-A")])
        let original = boxes(cards)
        XCTAssertEqual(original.count, 2)
        cards.update([reading("SIMULATED-A", name: "Z label", percent: 81), reading("SIMULATED-B", name: "A label", percent: 42)])
        XCTAssertEqual(boxes(cards).map(ObjectIdentifier.init), original.map(ObjectIdentifier.init))
        XCTAssertEqual(original.map { descendants($0).compactMap { $0 as? NSTextField }.first { $0.stringValue.hasSuffix("%") }?.stringValue }, ["81%", "42%"])
        cards.update([reading("SIMULATED-B", percent: 43)])
        XCTAssertEqual(boxes(cards).count, 1)
        XCTAssertTrue(boxes(cards).first === original[1])
    }

    func testAnnouncementsAreOnlyMeaningfulChangesInActiveControls() {
        var active = true
        var announcements: [String] = []
        let cards = DeviceCards(announce: { announcements.append($0) }, isActive: { _ in active })
        cards.update([reading("SIMULATED-A")])
        cards.update([reading("SIMULATED-A", percent: 80)])
        XCTAssertTrue(announcements.isEmpty, "Initial baselines and percentages must stay quiet")
        cards.update([reading("SIMULATED-A", percent: 80, state: .idle)])
        cards.update([reading("SIMULATED-A", percent: 80, state: .idle)])
        XCTAssertEqual(announcements, ["Magic Mouse: Not charging."])
        active = false
        cards.update([reading("SIMULATED-A", percent: 80)])
        XCTAssertEqual(announcements.count, 1)
        active = true
        cards.update([])
        XCTAssertEqual(announcements.last, "Magic Mouse no longer detected.")
        cards.update([])
        XCTAssertEqual(announcements.count, 2)
    }

    func testDuplicateConflictsRemainOneUnknownCard() throws {
        let cards = DeviceCards(announce: { _ in })
        cards.update([reading("SIMULATED-A", percent: 79), reading("SIMULATED-A", percent: 80)])
        XCTAssertEqual(boxes(cards).count, 1)
        let labels = descendants(try XCTUnwrap(boxes(cards).first)).compactMap { $0 as? NSTextField }
        XCTAssertEqual(labels.map(\.stringValue), ["Magic Mouse", "—"])
        XCTAssertEqual(labels[1].accessibilityLabel(), "Battery level unknown, Charging state unknown")
    }
}
