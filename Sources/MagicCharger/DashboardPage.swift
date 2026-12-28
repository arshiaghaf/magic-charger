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
        stack.spacing = DashboardStyle.sectionGap
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)
        topInset = stack.topAnchor.constraint(equalTo: document.topAnchor, constant: 16)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: DashboardStyle.outerInset),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -DashboardStyle.outerInset),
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
    // Common redlines: every full-width section starts at outerInset and
    // finishes at width - outerInset; row labels fill the leading column.
    static let outerInset: CGFloat = 26
    static let columnGap: CGFloat = 12
    static let sectionGap: CGFloat = 18
    static let rowHeight: CGFloat = 34
    static let rowGap: CGFloat = 2
    static let headingGap: CGFloat = 8
    static let trailingControlWidth: CGFloat = 54

    static func settingRow(label: NSView, controls: [NSView]) -> NSStackView {
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for control in controls {
            control.setContentHuggingPriority(.required, for: .horizontal)
            control.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        let row = NSStackView(views: [label] + controls)
        row.orientation = .horizontal
        row.alignment = .centerY
        row.distribution = .fill
        row.spacing = columnGap
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: rowHeight).isActive = true
        return row
    }

    static func settingLabel(_ title: String) -> NSTextField {
        NSTextField(wrappingLabelWithString: title)
    }

    static let initialContentRect = NSRect(x: 0, y: 0, width: 500, height: 370)

    static func title(_ string: String) -> NSTextField {
        let label = NSTextField(labelWithString: string)
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        return label
    }
}
