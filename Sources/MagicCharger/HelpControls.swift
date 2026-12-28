import AppKit

/// Help stays inline. Expanding it never starts a permission flow or opens another window.
final class HelpControls: NSObject {
    let view: NSStackView
    private let button = NSButton(title: "", target: nil, action: nil)
    private let topics = NSStackView()
    var onLayoutChange: (() -> Void)?

    override init() {
        button.bezelStyle = .inline
        button.setAccessibilityLabel("Help")
        button.font = .systemFont(ofSize: 14, weight: .medium)
        button.controlSize = .regular
        button.imagePosition = .imageOnly
        button.imageHugsTitle = true
        button.setAccessibilityHelp("Expand or collapse help for charging, accessories and notifications.")

        topics.orientation = .vertical
        topics.alignment = .leading
        topics.spacing = 14
        let entries = [
            ("Background monitoring", "Monitoring continues with the window closed. Reopen Magic Charger from Finder or Spotlight. The menu bar shows confirmed charging only. Magic Charger cannot stop charging automatically."),
            ("Accessory not listed?", "Connect the accessory and check its charge. Unsupported or stale readings may be unavailable. Muting affects alerts only."),
            ("Missing an alert?", "Check the alert switches and notification settings. Focus, screen sharing and scheduled delivery can silence or delay banners.")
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
        let heading = DashboardStyle.title("Help")
        heading.setAccessibilityElement(false)
        let disclosure = DashboardStyle.settingRow(label: heading, controls: [button])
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
