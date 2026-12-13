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

    private func present(_ r: Reading, content: MenuBarContent, showGlyph: Bool, target: AppDelegate) {
        let title = "\(r.name) — \(content.status)"
        let item: NSStatusItem
        if let existing = items[r.id] {
            item = existing
            if let heading = item.menu?.items.first, heading.title != title { heading.title = title }
        } else {
            item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            items[r.id] = item
            let menu = NSMenu(); menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
            menu.addItem(withTitle: "Settings…", action: #selector(AppDelegate.showSettings), keyEquivalent: ",").target = target
            menu.addItem(withTitle: "Quit Magic Charger", action: #selector(AppDelegate.quit), keyEquivalent: "q").target = target
            item.menu = menu
        }
        if item.button?.title != content.title { item.button?.title = content.title }
        if item.button?.imagePosition != .imageLeft { item.button?.imagePosition = .imageLeft }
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
