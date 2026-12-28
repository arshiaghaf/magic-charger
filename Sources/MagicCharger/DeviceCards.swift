import AppKit

/// Keeps existing views and their accessibility elements attached across telemetry updates.
final class DeviceCards {
    typealias MuteChange = (String, Bool) -> Void
    let view = NSStackView()
    var onLayoutChange: (() -> Void)?
    private var cards: [String: DeviceCard] = [:]
    private var orderedIDs: [String] = []
    private let empty = NSStackView()
    private let collectionNotice = NSTextField(wrappingLabelWithString: "Checking accessories…")
    private var lastCollectionMessage: String?
    private let onMuteChange: MuteChange
    private let announce: (String) -> Void
    private let isActive: (NSView) -> Bool
    private var hasUpdated = false
    private var compact = false
    var showsEmptyState: Bool { hasUpdated && orderedIDs.isEmpty && lastCollectionMessage == nil }

    init(announce: @escaping (String) -> Void = { message in
        NSAccessibility.post(element: NSApplication.shared, notification: .announcementRequested,
            userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.low.rawValue])
    }, isActive: @escaping (NSView) -> Bool = { $0.window?.isKeyWindow == true && NSApplication.shared.isActive },
         onMuteChange: @escaping MuteChange = { _, _ in }) {
        self.announce = announce
        self.onMuteChange = onMuteChange
        self.isActive = isActive
        view.orientation = .vertical; view.alignment = .leading; view.spacing = 14
        let icon = NSImageView(image: NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil) ?? NSImage())
        icon.symbolConfiguration = .init(pointSize: 36, weight: .light)
        icon.contentTintColor = .secondaryLabelColor
        icon.setAccessibilityHidden(true)
        let emptyTitle = DashboardStyle.title("No Magic accessories detected")
        let emptyHint = NSTextField(wrappingLabelWithString: "Connect a Magic Keyboard or Magic Mouse.")
        emptyHint.alignment = .center; emptyHint.textColor = .secondaryLabelColor
        empty.orientation = .vertical; empty.alignment = .centerX; empty.spacing = 6
        empty.edgeInsets = NSEdgeInsets(top: 10, left: 6, bottom: 10, right: 6)
        for item in [icon, emptyTitle, emptyHint] { empty.addArrangedSubview(item) }
        empty.setCustomSpacing(12, after: icon)
        emptyHint.widthAnchor.constraint(lessThanOrEqualTo: empty.widthAnchor, constant: -12).isActive = true
        empty.isHidden = true
        collectionNotice.font = .preferredFont(forTextStyle: .body); collectionNotice.textColor = .secondaryLabelColor
        view.addArrangedSubview(collectionNotice)
        collectionNotice.widthAnchor.constraint(equalTo: view.widthAnchor).isActive = true
        view.addArrangedSubview(empty)
        empty.widthAnchor.constraint(equalTo: view.widthAnchor).isActive = true
    }

    func updateLayout(availableWidth: CGFloat) {
        let compact = availableWidth < 360
        guard self.compact != compact else { return }
        self.compact = compact
        for card in cards.values { card.setCompact(compact) }
    }

    /// Returns whether the window needs a new fitting size and keyboard loop.
    @discardableResult
    func update(_ readings: [Reading], settings: DeviceSettings? = nil, collectionMessage: String? = nil) -> Bool {
        var needsLayout = !hasUpdated || collectionMessage != lastCollectionMessage
        let active = hasUpdated && !view.isHiddenOrHasHiddenAncestor && isActive(view)
        let shouldAnnounce = active && collectionMessage == nil && lastCollectionMessage == nil
        defer { hasUpdated = true; lastCollectionMessage = collectionMessage }
        if !hasUpdated || collectionMessage != lastCollectionMessage {
            collectionNotice.stringValue = collectionMessage ?? ""
            collectionNotice.isHidden = collectionMessage == nil
        }
        let readings = reconciled(settings?.labeled(readings) ?? readings)
        let byID = Dictionary(uniqueKeysWithValues: readings.map { ($0.id, $0) })
        var changes: [String] = []
        for id in orderedIDs where byID[id] == nil {
            guard let card = cards.removeValue(forKey: id) else { continue }
            needsLayout = true
            changes.append("\(card.name.stringValue) no longer detected.")
            view.removeArrangedSubview(card.view); card.view.removeFromSuperview()
        }
        orderedIDs.removeAll { byID[$0] == nil }
        let existingIDs = orderedIDs
        // Existing cards keep their reading order, even if a label changes.
        let additions = readings.filter { cards[$0.id] == nil }.sorted {
            $0.name == $1.name ? $0.id < $1.id : $0.name < $1.name
        }
        for reading in additions {
            needsLayout = true
            let card = DeviceCard(reading, muted: settings?.isMuted(reading.id), onMuteChange: onMuteChange)
            card.setCompact(compact)
            card.onLayoutChange = { [weak self] in self?.onLayoutChange?() }
            cards[reading.id] = card; orderedIDs.append(reading.id)
            view.addArrangedSubview(card.view)
            card.view.widthAnchor.constraint(equalTo: view.widthAnchor).isActive = true
            changes.append("\(reading.name) detected. \(card.state.stringValue).")
        }
        for id in existingIDs {
            guard let reading = byID[id], let card = cards[id] else { continue }
            let oldState = card.state.stringValue
            if card.update(reading, muted: settings?.isMuted(id)) { needsLayout = true }
            if oldState != card.state.stringValue { changes.append("\(reading.name): \(card.state.stringValue).") }
        }
        if needsLayout { empty.isHidden = !orderedIDs.isEmpty || collectionMessage != nil }
        // Do not announce percentages, startup baselines or background polling.
        if active, collectionMessage != lastCollectionMessage {
            announce(collectionMessage ?? "Accessory information is available again.")
        } else if shouldAnnounce, !changes.isEmpty { announce(changes.joined(separator: " ")) }
        return needsLayout
    }
}

private final class DeviceCard: NSObject {
    let view = NSBox()
    let name = NSTextField(wrappingLabelWithString: "")
    let state = NSTextField(wrappingLabelWithString: "")
    private let image = NSImageView()
    private let percent = NSTextField(labelWithString: "")
    private let content = NSStackView()
    private let meter = BatteryMeter()
    private let row = NSStackView()
    var onLayoutChange: (() -> Void)?
    private let mute = NSButton(title: "Mute automatic alerts", target: nil, action: nil)
    private let muteHint = NSTextField(wrappingLabelWithString: "Temporary choice · may reset after reconnecting or quitting.")
    private let id: String
    private let onMuteChange: DeviceCards.MuteChange
    private var lastSymbol: String?

    init(_ reading: Reading, muted: Bool?, onMuteChange: @escaping DeviceCards.MuteChange) {
        id = reading.id; self.onMuteChange = onMuteChange
        super.init()
        view.identifier = .init("accessory-card")
        view.boxType = .custom; view.cornerRadius = 10; view.borderWidth = 0; view.borderColor = .separatorColor
        view.fillColor = .clear; view.contentViewMargins = .zero
        image.setAccessibilityHidden(true)
        image.cell?.setAccessibilityHidden(true)
        image.contentTintColor = .secondaryLabelColor; image.imageScaling = .scaleProportionallyDown
        image.widthAnchor.constraint(equalToConstant: 32).isActive = true
        image.heightAnchor.constraint(equalToConstant: 40).isActive = true
        name.font = .systemFont(ofSize: 15, weight: .semibold)
        state.font = .preferredFont(forTextStyle: .body); state.textColor = .secondaryLabelColor
        let labels = NSStackView(views: [name, state])
        labels.orientation = .vertical; labels.alignment = .leading; labels.spacing = 4
        labels.setContentHuggingPriority(.defaultLow, for: .horizontal)
        name.widthAnchor.constraint(equalTo: labels.widthAnchor).isActive = true
        state.widthAnchor.constraint(equalTo: labels.widthAnchor).isActive = true
        percent.font = .monospacedDigitSystemFont(ofSize: 30, weight: .medium); percent.alignment = .right
        percent.setContentHuggingPriority(.required, for: .horizontal)
        percent.setContentCompressionResistancePriority(.required, for: .horizontal)
        for view in [image, labels, percent] { row.addArrangedSubview(view) }
        row.distribution = .fill
        row.spacing = DashboardStyle.columnGap; row.alignment = .centerY; row.translatesAutoresizingMaskIntoConstraints = false
        mute.setButtonType(.toggle)
        mute.bezelStyle = .accessoryBarAction
        mute.imagePosition = .imageOnly
        mute.image = NSImage(systemSymbolName: "bell", accessibilityDescription: nil)
        mute.alternateImage = NSImage(systemSymbolName: "bell.slash", accessibilityDescription: nil)
        mute.target = self; mute.action = #selector(changeMute)
        mute.widthAnchor.constraint(equalToConstant: DashboardStyle.trailingControlWidth).isActive = true
        mute.setContentHuggingPriority(.required, for: .horizontal)
        mute.setContentCompressionResistancePriority(.required, for: .horizontal)
        muteHint.font = .preferredFont(forTextStyle: .body); muteHint.textColor = .secondaryLabelColor
        meter.setAccessibilityElement(false); meter.setAccessibilityHidden(true)
        content.addArrangedSubview(row); content.addArrangedSubview(meter)
        meter.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        meter.heightAnchor.constraint(equalToConstant: 5).isActive = true
        content.orientation = .vertical; content.alignment = .leading; content.spacing = 12; content.translatesAutoresizingMaskIntoConstraints = false
        row.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        view.contentView!.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 0), content.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: 0),
            content.topAnchor.constraint(equalTo: view.topAnchor, constant: 10), content.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -10),
            view.heightAnchor.constraint(greaterThanOrEqualToConstant: 68)
        ])
        update(reading, muted: muted)
    }

    func setCompact(_ compact: Bool) {
        name.font = .systemFont(ofSize: compact ? 14 : 15, weight: .semibold)
        percent.font = .monospacedDigitSystemFont(ofSize: compact ? 23 : 30, weight: .medium)
    }

    @objc private func changeMute() {
        let muted = mute.state == .on
        if updateMuteHint(muted) { onLayoutChange?() }
        onMuteChange(id, muted)
    }

    private func updateMuteHint(_ muted: Bool?) -> Bool {
        let hide = muted != true || DeviceIdentity.isPersistent(id)
        guard muteHint.isHidden != hide else { return false }
        muteHint.isHidden = hide
        return true
    }

    @discardableResult func update(_ reading: Reading, muted: Bool?) -> Bool {
        var needsLayout = mute.isHidden != (muted == nil)
        if muted != nil, mute.superview == nil {
            row.addArrangedSubview(mute); content.addArrangedSubview(muteHint)
            muteHint.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        }
        mute.isHidden = muted == nil
        if updateMuteHint(muted) { needsLayout = true }
        if let muted = muted {
            let value: NSControl.StateValue = muted ? .on : .off
            if mute.state != value { mute.state = value }
            mute.toolTip = muted ? "Unmute alerts for \(reading.name)" : "Mute alerts for \(reading.name)"
            let label = "Mute automatic alerts for \(reading.name)"
            if mute.accessibilityLabel() != label { mute.setAccessibilityLabel(label) }
            let help = DeviceIdentity.isPersistent(id)
                ? "Silence this accessory's automatic alerts. The choice is saved only on this Mac; monitoring continues."
                : "Silence this accessory's automatic alerts for its current connection. This choice may reset after reconnecting or quitting. Monitoring continues."
            if mute.accessibilityHelp() != help { mute.setAccessibilityHelp(help) }
        }
        if name.stringValue != reading.name { name.stringValue = reading.name; needsLayout = true }
        if lastSymbol != reading.symbol {
            image.image = NSImage(systemSymbolName: reading.symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 28, weight: .light))
            lastSymbol = reading.symbol
        }
        let status: String
        switch reading.state {
        case .charging: status = "Charging"
        case .idle: status = "Not charging"
        case .unknown: status = reading.fullChargeEvidence ? "100% reported · charging state unknown" : "Charging state unknown"
        }
        if state.stringValue != status { state.stringValue = status; needsLayout = true }
        meter.update(percentage: reading.percent, charging: reading.state == .charging)
        let percentage = reading.percent.map { "\($0)%" } ?? "—"
        if percent.stringValue != percentage { percent.stringValue = percentage; needsLayout = true }
        let description = reading.percent.map { "\($0) percent" } ?? "Battery level unknown"
        if percent.accessibilityLabel() != description { percent.setAccessibilityLabel(description) }
        return needsLayout
    }
}

/// Decorative twin of the accessible percentage. Unknown readings have no
/// track: a blank track would suggest a real, empty battery.
private final class BatteryMeter: NSView {
    private var percentage: Int?
    private var charging = false

    func update(percentage: Int?, charging: Bool) {
        guard self.percentage != percentage || self.charging != charging || isHidden != (percentage == nil) else { return }
        self.percentage = percentage; self.charging = charging
        isHidden = percentage == nil
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let percentage, !bounds.isEmpty else { return }
        let track = NSBezierPath(roundedRect: bounds, xRadius: 2.5, yRadius: 2.5)
        NSColor.quaternaryLabelColor.setFill(); track.fill()
        track.addClip()
        let fraction = CGFloat(min(100, max(0, percentage))) / 100
        let width = bounds.width * fraction
        let origin = userInterfaceLayoutDirection == .rightToLeft ? bounds.maxX - width : bounds.minX
        let fill = NSRect(x: origin, y: bounds.minY, width: width, height: bounds.height)
        (charging ? NSColor.systemGreen : .secondaryLabelColor).setFill()
        NSBezierPath(roundedRect: fill, xRadius: 2.5, yRadius: 2.5).fill()
    }
}
