import AppKit

private final class TopDownDocument: NSView {
    override var isFlipped: Bool { true }
}

/// A fitted vertical document with its own native scroller. Switching destinations
/// hides the scroll view, so reading position, controls and accessibility identities survive.
final class DashboardPage: NSScrollView {
    private let document = TopDownDocument()
    private let stack = NSStackView()
    private var fitting = false
    private var topInset: NSLayoutConstraint!
    var centersShortContent = false

    init() {
        super.init(frame: .zero)
        hasVerticalScroller = true
        autohidesScrollers = true
        drawsBackground = false
        document.frame = DashboardStyle.initialContentRect
        documentView = document
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 20
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)
        topInset = stack.topAnchor.constraint(equalTo: document.topAnchor, constant: 16)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -20),
            topInset
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func append(_ view: NSView) {
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    override func layout() {
        super.layout()
        fitDocument()
    }

    func fitDocument() {
        guard !fitting, !isHidden, contentSize.width > 40 else { return }
        fitting = true
        defer { fitting = false }
        // Legacy (non-overlay) scrollers can change the clip width after the
        // first measurement. Fit to that width, not to the window's outer bounds.
        for _ in 0..<2 {
            let width = contentSize.width
            document.setFrameSize(NSSize(width: width, height: document.frame.height))
            document.layoutSubtreeIfNeeded()
            let contentHeight = ceil(stack.fittingSize.height)
            let height = max(contentSize.height, contentHeight + 36)
            let inset = centersShortContent ? max(16, (height - contentHeight) / 2) : 16
            if topInset.constant != inset { topInset.constant = inset }
            document.setFrameSize(NSSize(width: width, height: height))
            if width == contentSize.width { break }
        }
    }
}

enum DashboardStyle {
    static let initialContentRect = NSRect(x: 0, y: 0, width: 500, height: 370)

    static func title(_ string: String) -> NSTextField {
        let label = NSTextField(labelWithString: string)
        label.font = .preferredFont(forTextStyle: .headline)
        return label
    }

    /// A system-colored surface; place sibling sections in one group, rather
    /// than wrapping each control or subsection in another card.
    static func group(_ sections: [NSView]) -> NSBox {
        let box = NSBox()
        box.boxType = .custom
        box.titlePosition = .noTitle
        box.cornerRadius = 10
        box.borderColor = .separatorColor
        box.borderWidth = 0.5
        box.fillColor = .controlBackgroundColor
        box.contentViewMargins = .zero
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        for (index, section) in sections.enumerated() {
            if index > 0 {
                let line = NSBox()
                line.boxType = .separator
                line.setAccessibilityHidden(true)
                stack.addArrangedSubview(line)
                line.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
            stack.addArrangedSubview(section)
            section.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        let host = box.contentView!
        host.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 15), stack.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -15),
            stack.topAnchor.constraint(equalTo: box.topAnchor, constant: 14), stack.bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: -14)
        ])
        return box
    }
}
