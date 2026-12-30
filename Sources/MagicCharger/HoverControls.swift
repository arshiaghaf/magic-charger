import AppKit

/// Drive custom highlights at the window's refresh rate, only during a fade.
@MainActor
final class HoverFade {
    private var link: CADisplayLink?
    private var start: CFTimeInterval = 0
    private var duration: CFTimeInterval = 0
    private var from: CGFloat = 0
    private var target: CGFloat = 0
    private let update: (CGFloat) -> Void
    private(set) var value: CGFloat = 0

    init(update: @escaping (CGFloat) -> Void) { self.update = update }

    func set(_ inside: Bool, in view: NSView) {
        let end: CGFloat = inside ? 1 : 0
        guard view.window?.isVisible == true, !view.isHiddenOrHasHiddenAncestor,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            finish(at: end)
            return
        }
        guard end != target else { return }
        target = end
        from = value
        guard from != end else { finish(at: end); return }
        start = CACurrentMediaTime()
        duration = (inside ? 0.12 : 0.16) * sqrt(abs(end - from))
        if link == nil {
            let display = view.displayLink(target: self, selector: #selector(step(_:)))
            display.add(to: .main, forMode: .common)
            link = display
        }
    }

    @objc private func step(_ display: CADisplayLink) {
        let t = max(0, (display.targetTimestamp - start) / duration)
        guard t < 1 else { finish(at: target); return }
        value = from + (target - from) * t * t * (3 - 2 * t)
        update(value)
    }

    func finish(at end: CGFloat = 0) {
        link?.invalidate()
        link = nil
        target = end
        value = end
        update(end)
    }
}

extension NSView {
    func trackRowHover() {
        clipsToBounds = false
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited],
                                       owner: self, userInfo: nil))
    }

    private var rowHighlightRect: NSRect { bounds.insetBy(dx: -8, dy: 0) }

    func rowHoverFade() -> HoverFade {
        HoverFade { [weak self] _ in
            guard let self else { return }
            self.setNeedsDisplay(self.rowHighlightRect)
        }
    }

    func drawRowHighlight(_ value: CGFloat, radius: CGFloat) {
        guard value > 0 else { return }
        NSColor.labelColor.withAlphaComponent(0.06 * value).setFill()
        NSBezierPath(roundedRect: rowHighlightRect, xRadius: radius, yRadius: radius).fill()
    }
}

/// Only rows with one action forward clicks to the control.
final class HoverRow: NSStackView {
    private weak var control: NSControl?
    private lazy var fade = rowHoverFade()

    func activate(_ control: NSControl) {
        self.control = control
        trackRowHover()
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let hit = super.hitTest(point) else { return nil }
        guard let control, control.isEnabled else { return hit }
        return hit.isDescendant(of: control) || hit === control ? hit : self
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        guard visibleRect.contains(convert(event.locationInWindow, from: nil)), let control, control.isEnabled else { return }
        control.performClick(self)
    }

    override func mouseEntered(with event: NSEvent) { fade.set(true, in: self) }
    override func mouseExited(with event: NSEvent) { fade.set(false, in: self) }
    override func viewDidHide() { super.viewDidHide(); fade.finish() }
    override func viewWillMove(toWindow newWindow: NSWindow?) { fade.finish(); super.viewWillMove(toWindow: newWindow) }

    override func draw(_ dirtyRect: NSRect) {
        if control?.isEnabled == true { drawRowHighlight(fade.value, radius: 8) }
        super.draw(dirtyRect)
    }
}

final class HoverButton: NSButton {
    private var pointerArea: NSTrackingArea?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil && pointerArea == nil {
            let area = NSTrackingArea(rect: .zero, options: [.activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited],
                                      owner: self, userInfo: nil)
            pointerArea = area
            addTrackingArea(area)
        }
    }

    private lazy var fade = HoverFade { [weak self] amount in
        guard let self else { return }
        if amount == 0 { self.contentTintColor = .secondaryLabelColor }
        else if amount == 1 { self.contentTintColor = .controlAccentColor }
        else {
            self.effectiveAppearance.performAsCurrentDrawingAppearance {
                self.contentTintColor = NSColor.secondaryLabelColor.blended(withFraction: amount, of: .controlAccentColor)
            }
        }
    }

    override func mouseEntered(with event: NSEvent) { fade.set(true, in: self) }
    override func mouseExited(with event: NSEvent) { fade.set(false, in: self) }
    override func viewDidHide() { super.viewDidHide(); fade.finish() }
    override func viewWillMove(toWindow newWindow: NSWindow?) { fade.finish(); super.viewWillMove(toWindow: newWindow) }
}
