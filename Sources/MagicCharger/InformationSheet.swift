import AppKit

// AppKit supplies a separate sheet material over the window background.
private final class SheetCanvas: NSView {
    override func draw(_ dirtyRect: NSRect) {
        DashboardStyle.windowBackground.setFill()
        dirtyRect.fill()
    }
}

/// Keep keyboard dismissal available even when the selectable report has focus.
final class InformationSheet: NSWindow {
    private let done = NSButton(title: "Done", target: nil, action: nil)

    init(parent: NSWindow, report: String? = nil) {
        let width = min(parent.contentLayoutRect.width, report == nil ? 380 : 580)
        let height = min(parent.contentLayoutRect.height, report == nil ? 294 : 430)
        super.init(contentRect: NSRect(x: 0, y: 0, width: width, height: height),
                   styleMask: [.titled], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        let host = SheetCanvas(frame: contentView!.bounds)
        contentView = host
        done.target = self
        done.action = #selector(dismissSheet)
        done.keyEquivalent = "\r"
        DashboardStyle.styleAction(done)
        done.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(done)
        NSLayoutConstraint.activate([
            done.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -16),
            done.widthAnchor.constraint(greaterThanOrEqualToConstant: 80)
        ])
        if let report {
            title = "Technical Details"
            done.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -20).isActive = true
            addReport(report, to: host)
        } else {
            title = "About Magic Charger"
            done.centerXAnchor.constraint(equalTo: host.centerXAnchor).isActive = true
            addAbout(to: host)
        }
    }

    private func addAbout(to host: NSView) {
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityHidden(true)
        icon.widthAnchor.constraint(equalToConstant: 84).isActive = true
        icon.heightAnchor.constraint(equalTo: icon.widthAnchor).isActive = true
        let info = Bundle.main.infoDictionary
        let name = NSTextField(labelWithString: info?["CFBundleName"] as? String ?? "Magic Charger")
        name.font = .systemFont(ofSize: 21, weight: .semibold)
        let version = info?["CFBundleShortVersionString"] as? String ?? "Development"
        let release = NSTextField(labelWithString: "Version \(version)")
        release.textColor = .secondaryLabelColor
        release.isSelectable = true
        let description = NSTextField(wrappingLabelWithString: "Charging alerts for Magic Keyboard and Magic Mouse")
        description.alignment = .center
        let license = NSTextField(labelWithString: "© 2026 Arshia Ghaf · MIT License")
        license.font = .systemFont(ofSize: 12)
        license.textColor = .secondaryLabelColor
        let stack = NSStackView(views: [icon, name, release, description, license])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 5
        stack.setCustomSpacing(14, after: release)
        stack.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: host.topAnchor, constant: 18),
            description.widthAnchor.constraint(equalTo: stack.widthAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: done.topAnchor, constant: -12)
        ])
    }

    private func addReport(_ report: String, to host: NSView) {
        let heading = DashboardStyle.sectionHeading(title, symbol: "list.bullet.rectangle")
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.backgroundColor = DashboardStyle.panelBackground
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 12
        scroll.layer?.masksToBounds = true
        for view in [heading, scroll] {
            view.translatesAutoresizingMaskIntoConstraints = false
            host.addSubview(view)
            view.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 20).isActive = true
            view.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -20).isActive = true
        }
        NSLayoutConstraint.activate([
            heading.topAnchor.constraint(equalTo: host.topAnchor, constant: 14),
            scroll.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 10),
            scroll.bottomAnchor.constraint(equalTo: done.topAnchor, constant: -14)
        ])
        host.layoutSubtreeIfNeeded()
        let text = NSTextView(frame: scroll.contentView.bounds)
        text.drawsBackground = false
        text.isEditable = false
        text.isSelectable = true
        text.isVerticallyResizable = true
        text.autoresizingMask = [.width]
        text.textContainer?.widthTracksTextView = true
        text.textContainerInset = NSSize(width: 10, height: 12)
        text.setAccessibilityLabel(title)
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        style.paragraphSpacing = 3
        let body = NSMutableAttributedString(string: report, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 12, weight: .regular),
            .foregroundColor: NSColor.textColor, .paragraphStyle: style
        ])
        report.enumerateSubstrings(in: report.startIndex..., options: .byLines) { line, range, _, _ in
            if line?.hasPrefix("Magic ") == true && line?.contains(" — ") == true {
                body.addAttribute(.font, value: NSFont.systemFont(ofSize: 14, weight: .semibold),
                                  range: NSRange(range, in: report))
            }
        }
        text.textStorage?.setAttributedString(body)
        scroll.documentView = text
        initialFirstResponder = text
    }

    @objc private func dismissSheet() { sheetParent?.endSheet(self) }

    override func cancelOperation(_ sender: Any?) { dismissSheet() }

    // Plain Return can go straight to the text system, bypassing key equivalents.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
           [36, 76].contains(event.keyCode) {
            dismissSheet()
            return
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if (modifiers.isEmpty && [36, 53, 76].contains(event.keyCode)) ||
            (modifiers == .command && event.charactersIgnoringModifiers?.lowercased() == "w") {
            dismissSheet()
            return true
        }
        if modifiers == .command, let text = firstResponder as? NSTextView {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "a": text.selectAll(nil); return true
            case "c": text.copy(nil); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}
