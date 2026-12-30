import AppKit

/// Help stays inline. Expanding it never starts a permission flow or opens another window.
final class HelpControls: NSObject {
    let view: NSStackView
    private let button = NSButton(title: "", target: nil, action: nil)
    private let topics = NSStackView()
    var onLayoutChange: (() -> Void)?

    override init() {
        button.isBordered = false
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true
        button.widthAnchor.constraint(greaterThanOrEqualToConstant: 36).isActive = true
        button.setAccessibilityLabel("Help")
        button.font = .systemFont(ofSize: 14, weight: .medium)
        button.controlSize = .large
        button.imagePosition = .imageOnly
        button.imageHugsTitle = true
        button.setAccessibilityHelp("Expand or collapse help for charging, accessories and notifications.")

        topics.orientation = .vertical
        topics.alignment = .leading
        topics.spacing = 14
        let entries = [
            ("Background monitoring", "Monitoring continues when you close this window. Reopen Magic Charger from Finder or Spotlight. To stop monitoring, quit the app. Magic Charger cannot stop charging automatically."),
            ("Accessory not listed?", "Check that your Magic Keyboard or Magic Mouse is on and connected to this Mac."),
            ("Missing an alert?", "Check for a crossed-out bell beside the accessory. Review Notifications above. Focus, screen sharing, or scheduled delivery can delay or hide banners.")
        ]
        for (title, body) in entries {
            let heading = NSTextField(labelWithString: title)
            heading.font = .systemFont(ofSize: 14, weight: .semibold)
            let text = NSTextField(wrappingLabelWithString: body)
            text.font = .systemFont(ofSize: 13)
            text.textColor = .secondaryLabelColor
            text.isSelectable = true
            let group = NSStackView(views: [heading, text])
            group.orientation = .vertical
            group.alignment = .leading
            group.spacing = 4
            topics.addArrangedSubview(group)
            group.widthAnchor.constraint(equalTo: topics.widthAnchor).isActive = true
            text.widthAnchor.constraint(equalTo: group.widthAnchor).isActive = true
        }
        topics.isHidden = true
        let heading = DashboardStyle.sectionHeading("Help", symbol: "questionmark.circle")
        heading.setAccessibilityElement(false)
        let disclosure = DashboardStyle.settingRow(label: heading, controls: [button])
        (disclosure as? HoverRow)?.activate(button)
        view = NSStackView(views: [disclosure, topics])
        view.orientation = .vertical
        view.alignment = .leading
        view.spacing = 10
        super.init()
        topics.widthAnchor.constraint(equalTo: view.widthAnchor).isActive = true
        disclosure.widthAnchor.constraint(equalTo: view.widthAnchor).isActive = true
        button.target = self
        button.action = #selector(toggleHelp)
        updateDisclosure()
    }

    @objc private func toggleHelp() {
        topics.isHidden.toggle()
        updateDisclosure()
        onLayoutChange?()
    }

    private func updateDisclosure() {
        button.image = NSImage(systemSymbolName: topics.isHidden ? "chevron.forward" : "chevron.down", accessibilityDescription: nil)
        button.setAccessibilityExpanded(!topics.isHidden)
    }
}
