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
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: DashboardStyle.pageInset),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -DashboardStyle.pageInset),
            topInset
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func append(_ view: NSView) {
        stack.addArrangedSubview(view)
        view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    @discardableResult func appendPanel(_ view: NSView) -> NSBox {
        let panel = NSBox()
        panel.boxType = .custom
        panel.borderWidth = 1
        panel.borderColor = .quaternaryLabelColor
        panel.fillColor = DashboardStyle.panelBackground
        panel.cornerRadius = 16
        panel.contentViewMargins = .zero
        view.translatesAutoresizingMaskIntoConstraints = false
        panel.contentView!.addSubview(view)
        let inset = DashboardStyle.panelInset
        NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: panel.leadingAnchor, constant: inset),
            view.trailingAnchor.constraint(equalTo: panel.trailingAnchor, constant: -inset),
            view.topAnchor.constraint(equalTo: panel.topAnchor, constant: 12),
            view.bottomAnchor.constraint(equalTo: panel.bottomAnchor, constant: -12)
        ])
        stack.addArrangedSubview(panel)
        panel.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        return panel
    }

    var naturalHeight: CGFloat { ceil(stack.fittingSize.height) + 2 * DashboardStyle.pageInset }

    func revealSection(_ section: NSView) {
        let top = section.convert(section.bounds, to: document).minY - 24
        let y = max(0, min(top, document.bounds.height - contentSize.height))
        contentView.scroll(to: NSPoint(x: 0, y: y))
        reflectScrolledClipView(contentView)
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
            let height = max(contentSize.height, contentHeight + 2 * DashboardStyle.pageInset)
            let inset = centersShortContent ? max(16, (height - contentHeight) / 2) : 16
            if topInset.constant != inset { topInset.constant = inset }
            document.setFrameSize(NSSize(width: width, height: height))
            if width == contentSize.width { break }
        }
    }
}

enum DashboardStyle {
    static let windowBackground = surface(dark: 0x08, light: .windowBackgroundColor)
    static let panelBackground = surface(dark: 0x11, light: .controlBackgroundColor)

    private static func surface(dark: CGFloat, light: NSColor) -> NSColor {
        let value = dark / 255
        let shade = NSColor(srgbRed: value, green: value, blue: value, alpha: 1)
        return NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? shade : light
        }
    }

    // Common redlines: every full-width section starts at outerInset and
    // finishes at width - outerInset; row labels fill the leading column.
    static let pageInset: CGFloat = 16
    static let panelInset: CGFloat = 16
    static let outerInset = pageInset + panelInset
    static let columnGap: CGFloat = 9
    static let sectionGap: CGFloat = 12
    static let rowHeight: CGFloat = 34
    static let rowGap: CGFloat = 2
    static let headingGap: CGFloat = 8
    static let trailingControlWidth: CGFloat = 54

    static func styleAction(_ button: NSButton) {
        button.controlSize = .large
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            button.bezelStyle = .glass
            return
        }
        #endif
        button.bezelStyle = .push
    }

    static func percentage(_ value: String, font: NSFont) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .right
        let text = NSMutableAttributedString(string: value, attributes: [
            .font: font, .paragraphStyle: paragraph, .foregroundColor: NSColor.labelColor
        ])
        if value.hasSuffix("%") {
            text.addAttributes([.foregroundColor: NSColor.secondaryLabelColor],
                               range: NSRange(location: text.length - 1, length: 1))
        }
        return text
    }

    static func sectionHeading(_ title: String, symbol: String, detail: NSTextField? = nil) -> NSStackView {
        let icon = NSImageView()
        icon.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        icon.symbolConfiguration = .init(pointSize: 17, weight: .medium)
        icon.contentTintColor = .systemTeal
        icon.setAccessibilityHidden(true)
        icon.cell?.setAccessibilityHidden(true)
        icon.widthAnchor.constraint(equalToConstant: 26).isActive = true

        let heading = self.title(title)
        heading.font = .systemFont(ofSize: 16, weight: .semibold)
        let labels = NSStackView(views: [heading])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 3
        if let detail {
            detail.textColor = .secondaryLabelColor
            detail.font = .systemFont(ofSize: 13)
            labels.addArrangedSubview(detail)
            detail.widthAnchor.constraint(equalTo: labels.widthAnchor).isActive = true
        }
        let header = NSStackView(views: [icon, labels])
        header.alignment = .centerY
        header.spacing = 9
        header.heightAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true
        return header
    }

    static func settingRow(label: NSView, controls: [NSView]) -> NSStackView {
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for control in controls {
            control.setContentHuggingPriority(.required, for: .horizontal)
            control.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        let row = HoverRow(views: [label] + controls)
        if let toggle = controls.last as? NSSwitch {
            row.activate(toggle)
        }
        row.orientation = .horizontal
        row.alignment = .centerY
        row.distribution = .fill
        row.spacing = columnGap
        row.heightAnchor.constraint(greaterThanOrEqualToConstant: rowHeight).isActive = true
        return row
    }

    static func settingLabel(_ title: String) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: title)
        label.font = .systemFont(ofSize: 14)
        label.setAccessibilityElement(false)
        return label
    }

    static let initialContentRect = NSRect(x: 0, y: 0, width: 500, height: 300)

    static func title(_ string: String) -> NSTextField {
        let label = NSTextField(labelWithString: string)
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        return label
    }
}
