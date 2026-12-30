import AppKit

final class MenuBarPresenter {
    private var items: [String: NSStatusItem] = [:]
    private var itemImageSignatures: [String: String] = [:]

    func clear() {
        items.values.forEach { NSStatusBar.system.removeStatusItem($0) }
        items.removeAll()
        itemImageSignatures.removeAll()
    }

    @discardableResult
    func update(_ readings: [Reading], preferences: MenuBarPreferences, target: AppDelegate) -> Int {
        // Reuse items so an open menu is not destroyed on each telemetry update.
        var activeIDs = Set<String>()
        for reading in readings {
            guard let content = MenuBarContent(reading, preferences: preferences) else { continue }
            activeIDs.insert(reading.id)
            present(reading, content: content, showGlyph: preferences.deviceGlyph, target: target)
        }
        for id in Array(items.keys) where !activeIDs.contains(id) {
            NSStatusBar.system.removeStatusItem(items.removeValue(forKey: id)!)
            itemImageSignatures.removeValue(forKey: id)
        }
        return activeIDs.count
    }

    private static func updateHeading(_ item: NSMenuItem, name: String, status: String, level: String?) {
        let title = [name, status, level].compactMap { $0 }.joined(separator: " · ")
        guard item.view == nil || item.title != title else { return }
        item.title = title
        let device = NSTextField(labelWithString: name)
        device.font = .systemFont(ofSize: 13, weight: .semibold)
        device.lineBreakMode = .byTruncatingMiddle
        let state = NSTextField(labelWithString: status)
        state.font = .systemFont(ofSize: 12)
        state.textColor = .secondaryLabelColor
        let charge = NSTextField(labelWithString: level ?? "")
        charge.font = .monospacedDigitSystemFont(ofSize: 18, weight: .medium)
        charge.alignment = .right
        let trailing: CGFloat = level == nil ? 0 : 62
        let width = min(340, max(270, device.fittingSize.width + trailing + 32))
        let row = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 50))
        device.frame = NSRect(x: 14, y: 25, width: width - trailing - 28, height: 18)
        state.frame = NSRect(x: 14, y: 8, width: width - trailing - 28, height: 16)
        charge.frame = NSRect(x: width - 76, y: 13, width: 62, height: 24)
        device.autoresizingMask = [.width]
        state.autoresizingMask = [.width]
        charge.autoresizingMask = [.minXMargin]
        row.addSubview(device)
        row.addSubview(state)
        if level != nil { row.addSubview(charge) }
        item.view = row
    }

    static func menu(name: String, status: String, level: String?, target: AnyObject) -> NSMenu {
        let menu = NSMenu()
        let summary = NSMenuItem.sectionHeader(title: name)
        updateHeading(summary, name: name, status: status, level: level)
        menu.addItem(summary)
        menu.addItem(.separator())
        func command(_ title: String, symbol: String, action: Selector, key: String) {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            entry.target = target
            entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        command("Show Accessories", symbol: "keyboard", action: #selector(AppDelegate.showAccessories), key: "1")
        command("Settings…", symbol: "gearshape", action: #selector(AppDelegate.showSettings), key: ",")
        menu.addItem(.separator())
        command("Quit Magic Charger", symbol: "power", action: #selector(AppDelegate.quit), key: "q")
        return menu
    }

    private func present(_ r: Reading, content: MenuBarContent, showGlyph: Bool, target: AppDelegate) {
        let level = r.percent.map { "\($0)%" }
        let item: NSStatusItem
        if let existing = items[r.id] {
            item = existing
            if let heading = item.menu?.items.first {
                Self.updateHeading(heading, name: r.name, status: content.status, level: level)
            }
        } else {
            item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            items[r.id] = item
            item.menu = Self.menu(name: r.name, status: content.status, level: level, target: target)
        }
        if let button = item.button, button.title != content.title {
            button.attributedTitle = MenuBarIcon.attributedTitle(content.title)
        }
        let position: NSControl.ImagePosition = !showGlyph ? .noImage : content.title.isEmpty ? .imageOnly : .imageLeft
        if item.button?.imagePosition != position { item.button?.imagePosition = position }
        let imageSignature = "\(r.symbol):\(showGlyph)"
        if itemImageSignatures[r.id] != imageSignature {
            item.button?.image = showGlyph ? MenuBarIcon.image(symbol: r.symbol) : nil
            itemImageSignatures[r.id] = imageSignature
        }
        let description = content.accessibilityLabel
        if item.button?.toolTip != description {
            item.button?.setAccessibilityLabel(description)
            item.button?.toolTip = description
        }
    }
}
