import AppKit

/// Only the middle item uses accessory data. The example is display text
/// scoped to this view and never creates a reading or a system status item.
final class MenuBarPreview: NSView {
    private let glyph = NSImageView()
    private let label = NSTextField(labelWithString: "")
    private let caption = NSTextField(labelWithString: "")
    private let clock = NSTextField(labelWithString: "")
    private let apple = symbol("apple.logo", size: 14)
    private let wifi = symbol("wifi", size: 13)
    private let spotlight = symbol("magnifyingglass", size: 13)
    private let controlCenter = symbol("switch.2", size: 14)

    private static func symbol(_ name: String, size: CGFloat) -> NSImageView {
        let view = NSImageView()
        view.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .medium))
        view.contentTintColor = .labelColor
        view.imageScaling = .scaleProportionallyUpOrDown
        view.frame.size = NSSize(width: name == "wifi" ? 20 : 17, height: 18)
        return view
    }

    private var displayedSymbol: String?
    private var reading: Reading?
    private var preferences = MenuBarPreferences()

    init() {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityChildren([])
        glyph.contentTintColor = .labelColor
        caption.font = .systemFont(ofSize: 13, weight: .semibold)
        clock.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        glyph.frame.size = NSSize(width: 18, height: 18)
        for view in [apple, caption, glyph, label, wifi, spotlight, controlCenter, clock] as [NSView] {
            view.setAccessibilityElement(false)
            addSubview(view)
        }
        heightAnchor.constraint(equalToConstant: 34).isActive = true
        refresh()
    }

    // Use the real item's point sizes even in a narrow window. Give up
    // decorative neighbors before compressing any part of the preview.
    override func layout() {
        super.layout()
        let inset: CGFloat = 12
        let gap: CGFloat = 13
        for field in [caption, label, clock] { field.sizeToFit() }
        func place(_ view: NSView, at x: CGFloat) {
            view.setFrameOrigin(NSPoint(x: x, y: round(bounds.midY - view.frame.height / 2)))
        }
        place(apple, at: inset)
        place(caption, at: apple.frame.maxX + 10)
        let itemWidth = (glyph.isHidden ? 0 : 18) + (label.isHidden ? 0 : label.frame.width)
            + (glyph.isHidden || label.isHidden ? 0 : 2)
        var right = bounds.maxX - inset
        let neighbors = [clock, controlCenter, spotlight, wifi] as [NSView]
        var required = caption.frame.maxX + 16 + itemWidth
        for view in neighbors { required += view.frame.width + gap }
        var hidden = Set<NSView>()
        for view in [spotlight, clock, controlCenter] as [NSView] where required > right {
            hidden.insert(view)
            required -= view.frame.width + gap
        }
        for view in neighbors {
            view.isHidden = hidden.contains(view)
            guard !view.isHidden else { continue }
            right -= view.frame.width
            place(view, at: right)
            right -= gap
        }
        place(glyph, at: right - itemWidth)
        place(label, at: right - label.frame.width)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 9, yRadius: 9)
        NSColor.labelColor.withAlphaComponent(0.07).setFill()
        shape.fill()
        NSGradient(starting: NSColor.systemIndigo.withAlphaComponent(0.15),
                   ending: NSColor.systemTeal.withAlphaComponent(0.12))?.draw(in: shape, angle: 8)
        NSColor.labelColor.withAlphaComponent(0.09).setStroke()
        shape.stroke()
    }

    func update(preferences: MenuBarPreferences) {
        self.preferences = preferences
        refresh()
    }

    func update(readings: [Reading]) {
        let active = readings.filter { $0.active }
        reading = active.first { $0.id == reading?.id } ?? active.min { $0.name < $1.name }
        refresh()
    }

    private func refresh() {
        let live = reading.flatMap { MenuBarContent($0, preferences: preferences) }
        let title = live?.title ?? MenuBarContent.title(level: "82%", full: false, preferences: preferences)
        caption.stringValue = live == nil ? "Example" : "Preview"
        clock.stringValue = Date.now.formatted(date: .omitted, time: .shortened)
        needsLayout = true
        let symbol = live == nil ? "keyboard" : (reading?.symbol ?? "keyboard")
        if displayedSymbol != symbol {
            displayedSymbol = symbol
            glyph.image = MenuBarIcon.image(symbol: symbol)
        }
        glyph.isHidden = !preferences.deviceGlyph
        if label.stringValue != title {
            label.attributedStringValue = MenuBarIcon.attributedTitle(title)
        }
        label.isHidden = title.isEmpty
        let description = live == nil ? "Example of the menu bar while charging" : "Menu bar preview for \(reading?.name ?? "accessory")"
        toolTip = description
        setAccessibilityLabel(description)
        setAccessibilityValue([preferences.deviceGlyph ? symbol : nil, title.isEmpty ? nil : title].compactMap { $0 }.joined(separator: " "))
    }
}
