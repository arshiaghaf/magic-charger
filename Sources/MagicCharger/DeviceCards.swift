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
        view.orientation = .vertical; view.alignment = .leading; view.spacing = 12
        let icon = NSImageView(image: NSImage(systemSymbolName: "keyboard", accessibilityDescription: nil) ?? NSImage())
        icon.symbolConfiguration = .init(pointSize: 36, weight: .light)
        icon.contentTintColor = .secondaryLabelColor
        icon.setAccessibilityHidden(true)
        let emptyTitle = DashboardStyle.title("No Magic accessories detected")
        let emptyHint = NSTextField(wrappingLabelWithString: "Connect a Magic Keyboard or Magic Mouse. You can close this window while you wait.")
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
        let compact = availableWidth < 386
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
            changes.append("\(card.deviceName) no longer detected.")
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
            changes.append("\(reading.name) detected. \(card.status).")
        }
        for id in existingIDs {
            guard let reading = byID[id], let card = cards[id] else { continue }
            let oldState = card.status
            if card.update(reading, muted: settings?.isMuted(id)) { needsLayout = true }
            if oldState != card.status { changes.append("\(reading.name): \(card.status).") }
        }
        if needsLayout { empty.isHidden = !orderedIDs.isEmpty || collectionMessage != nil }
        // Do not announce percentages, startup baselines or background polling.
        if active, collectionMessage != lastCollectionMessage {
            announce(collectionMessage ?? "Accessory information is available again.")
        } else if shouldAnnounce, !changes.isEmpty { announce(changes.joined(separator: " ")) }
        return needsLayout
    }
}

/// Visual feedback only. The bell retains its own hit target.
private final class DeviceRowBox: NSBox {
    private var highlightRect: NSRect { bounds.insetBy(dx: -8, dy: 0) }
    private lazy var fade = HoverFade { [weak self] _ in
        guard let self else { return }
        self.setNeedsDisplay(self.highlightRect)
    }

    override func mouseEntered(with event: NSEvent) { fade.set(true, in: self) }
    override func mouseExited(with event: NSEvent) { fade.set(false, in: self) }
    override func viewDidHide() { super.viewDidHide(); fade.finish() }
    override func viewWillMove(toWindow newWindow: NSWindow?) { fade.finish(); super.viewWillMove(toWindow: newWindow) }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard fade.value > 0 else { return }
        NSColor.labelColor.withAlphaComponent(0.06 * fade.value).setFill()
        NSBezierPath(roundedRect: highlightRect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
    }
}

private final class DeviceCard: NSObject {
    let view = DeviceRowBox()
    private let name = NSTextField(wrappingLabelWithString: "")
    private(set) var status = ""
    private(set) var deviceName = ""
    private let image = BatteryDial()
    private let percent = NSTextField(labelWithString: "")
    private let content = NSStackView()
    private var dialSize: NSLayoutConstraint!
    private let row = NSStackView()
    var onLayoutChange: (() -> Void)?
    private let mute = NSButton(title: "Mute automatic alerts", target: nil, action: nil)
    private let muteHint = NSTextField(wrappingLabelWithString: "Alerts may turn back on when you reconnect or reopen the app.")
    private let id: String
    private let onMuteChange: DeviceCards.MuteChange
    private var lastSymbol: String?

    init(_ reading: Reading, muted: Bool?, onMuteChange: @escaping DeviceCards.MuteChange) {
        id = reading.id; self.onMuteChange = onMuteChange
        super.init()
        view.identifier = .init("accessory-card")
        view.clipsToBounds = false
        view.addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited],
                                            owner: view, userInfo: nil))
        view.boxType = .custom; view.cornerRadius = 10; view.borderWidth = 0; view.borderColor = .separatorColor
        view.fillColor = .clear; view.contentViewMargins = .zero
        image.wantsLayer = true
        image.setAccessibilityHidden(true)
        image.cell?.setAccessibilityHidden(true)
        image.contentTintColor = .labelColor; image.imageScaling = .scaleProportionallyDown
        dialSize = image.widthAnchor.constraint(equalToConstant: 64)
        dialSize.isActive = true
        image.heightAnchor.constraint(equalTo: image.widthAnchor).isActive = true
        name.font = .systemFont(ofSize: 19, weight: .semibold)
        name.setContentHuggingPriority(.defaultLow, for: .horizontal)
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        percent.font = .monospacedDigitSystemFont(ofSize: 19, weight: .semibold); percent.alignment = .right
        percent.setContentHuggingPriority(.required, for: .horizontal)
        percent.setContentCompressionResistancePriority(.required, for: .horizontal)
        for view in [image, name, percent] { row.addArrangedSubview(view) }
        row.distribution = .fill
        row.spacing = DashboardStyle.columnGap; row.alignment = .centerY; row.translatesAutoresizingMaskIntoConstraints = false
        mute.setButtonType(.toggle)
        DashboardStyle.styleAction(mute)
        mute.heightAnchor.constraint(equalToConstant: 34).isActive = true
        mute.imagePosition = .imageOnly
        mute.image = NSImage(systemSymbolName: "bell", accessibilityDescription: nil)
        mute.alternateImage = NSImage(systemSymbolName: "bell.slash.fill", accessibilityDescription: nil)
        mute.target = self; mute.action = #selector(changeMute)
        mute.widthAnchor.constraint(equalToConstant: 34).isActive = true
        mute.setContentHuggingPriority(.required, for: .horizontal)
        mute.setContentCompressionResistancePriority(.required, for: .horizontal)
        muteHint.font = .preferredFont(forTextStyle: .body); muteHint.textColor = .secondaryLabelColor
        content.addArrangedSubview(row)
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
        dialSize.constant = compact ? 40 : 68
        row.setCustomSpacing(compact ? 8 : 12, after: image)
        name.font = .systemFont(ofSize: compact ? 13 : 19, weight: .semibold)
        percent.font = .monospacedDigitSystemFont(ofSize: compact ? 13 : 19, weight: .semibold)
        stylePercentage(percent.stringValue)
    }

    private func stylePercentage(_ value: String) {
        let font = percent.font ?? .systemFont(ofSize: 20)
        percent.attributedStringValue = DashboardStyle.percentage(value, font: font)
    }

    @objc private func changeMute() {
        let muted = mute.state == .on
        mute.toolTip = muteAction(muted, name: deviceName)
        if updateMuteHint(muted) { onLayoutChange?() }
        onMuteChange(id, muted)
    }

    private func muteAction(_ muted: Bool, name: String) -> String {
        muted ? "Unmute alerts for \(name)" : "Mute alerts for \(name)"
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
            row.addArrangedSubview(mute)
            // Keep percentages aligned with the thresholds in Settings.
            row.setCustomSpacing(DashboardStyle.columnGap + DashboardStyle.trailingControlWidth - 34, after: percent)
            content.addArrangedSubview(muteHint)
            muteHint.widthAnchor.constraint(equalTo: content.widthAnchor).isActive = true
        }
        mute.isHidden = muted == nil
        if updateMuteHint(muted) { needsLayout = true }
        if let muted = muted {
            let value: NSControl.StateValue = muted ? .on : .off
            if mute.state != value { mute.state = value }
            mute.toolTip = muteAction(muted, name: reading.name)
            let label = "Mute automatic alerts for \(reading.name)"
            if mute.accessibilityLabel() != label { mute.setAccessibilityLabel(label) }
            let help = DeviceIdentity.isPersistent(id)
                ? "Mute alerts on this Mac. Battery monitoring stays on."
                : "Mute alerts for this connection. Monitoring continues. Alerts may resume after reconnecting or quitting."
            if mute.accessibilityHelp() != help { mute.setAccessibilityHelp(help) }
        }
        deviceName = reading.name
        let state = reading.fresh(at: Date()) ? reading.state : .unknown
        let title = state == .charging ? "\(deviceName) ⚡️" : deviceName
        if name.stringValue != title {
            name.stringValue = title
            name.cell?.setAccessibilityValue(deviceName)
            needsLayout = true
        }
        if lastSymbol != reading.symbol {
            image.image = NSImage(systemSymbolName: reading.symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 24, weight: .medium))
            lastSymbol = reading.symbol
        }
        let previousStatus = status
        switch state {
        case .charging: status = reading.percent == 100 ? "Fully charged" : "Charging"
        case .idle: status = "Not charging"
        case .unknown: status = reading.fullChargeEvidence ? "100% reported · charging state unknown" : "Charging state unknown"
        }
        if previousStatus != status {
            name.toolTip = status
            needsLayout = true
        }
        if image.toolTip != status { image.toolTip = status }
        image.update(percentage: reading.percent, charging: state == .charging)
        let percentage = reading.percent.map { "\($0)%" } ?? "—"
        if percent.stringValue != percentage { stylePercentage(percentage); needsLayout = true }
        let level = reading.percent.map { "\($0) percent" } ?? "Battery level unknown"
        let description = "\(level), \(status)"
        if percent.accessibilityLabel() != description {
            percent.toolTip = status
            percent.cell?.setAccessibilityValue("\(percentage), \(status)")
            percent.setAccessibilityLabel(description)
        }
        return needsLayout
    }
}

/// Decorative twin of the accessible percentage. Unknown readings have no
/// track: a blank track would suggest a real, empty battery.
private final class BatteryDial: NSImageView {
    // Symbols have different optical alignment insets. The dial itself needs
    // a square frame independent of the image currently inside it.
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets() }

    private var percentage: Int?
    private var charging = false

    private let fill = CAShapeLayer()

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshFill()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NSWorkspace.shared.notificationCenter.removeObserver(self, name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
        if let window {
            NotificationCenter.default.addObserver(self, selector: #selector(displayChanged),
                name: NSWindow.didChangeOcclusionStateNotification, object: window)
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(displayChanged),
                name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        }
        refreshFill()
    }

    @objc private func displayChanged() {
        needsDisplay = true
        refreshFill()
    }

    override func viewDidHide() { super.viewDidHide(); fill.removeAllAnimations() }
    override func viewDidUnhide() { super.viewDidUnhide(); refreshFill() }
    override func layout() { super.layout(); refreshFill() }

    // Sweep a highlight over the measured charge only. The remaining track
    // stays untouched so the motion never implies a higher battery level.
    private func refreshFill() {
        guard charging, let percentage, percentage > 0, percentage < 100,
              window?.occlusionState.contains(.visible) == true,
              !isHiddenOrHasHiddenAncestor, bounds.width > 0,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              !NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast else {
            fill.removeAllAnimations()
            return
        }
        if fill.superlayer == nil { layer?.addSublayer(fill) }
        let thickness = bounds.width * 0.072
        let radius = bounds.width / 2 - thickness
        let sweep = CGFloat(percentage) / 100 * 2 * .pi
        let cap = min(thickness / (2 * radius), sweep * 0.49)
        let path = CGMutablePath()
        // Shape layers use unflipped local coordinates.
        path.addArc(center: CGPoint(x: bounds.midX, y: bounds.midY), radius: radius,
                    startAngle: .pi / 2 - cap, endAngle: .pi / 2 - sweep + cap, clockwise: true)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.frame = bounds
        fill.path = path
        fill.lineWidth = thickness
        fill.lineCap = .round
        fill.fillColor = nil
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        fill.strokeColor = (dark ? NSColor.white : NSColor(srgbRed: 0, green: 0.42, blue: 0.28, alpha: 1)).cgColor
        fill.opacity = 0
        CATransaction.commit()
        guard fill.animation(forKey: "charge") == nil else { return }
        let progress = CABasicAnimation(keyPath: "strokeEnd")
        progress.fromValue = 0
        progress.toValue = 1
        progress.duration = 1.65
        progress.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        let fade = CAKeyframeAnimation(keyPath: "opacity")
        fade.values = [0, 0.6, 0.48, 0]
        fade.keyTimes = [0, 0.15, 0.7, 1]
        fade.duration = 2.25
        let cycle = CAAnimationGroup()
        cycle.animations = [progress, fade]
        cycle.duration = 2.8
        cycle.repeatCount = .infinity
        fill.add(cycle, forKey: "charge")
    }

    func update(percentage: Int?, charging: Bool) {
        guard self.percentage != percentage || self.charging != charging else { return }
        self.percentage = percentage
        self.charging = charging
        refreshFill()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let inset = bounds.width * 0.23
        cell?.draw(withFrame: bounds.insetBy(dx: inset, dy: inset), in: self)
        guard !bounds.isEmpty else { return }
        guard let percentage else { return }
        let thickness = bounds.width * 0.072
        let diameter = min(bounds.width, bounds.height) - 2 * thickness
        let ring = NSRect(x: bounds.midX - diameter / 2, y: bounds.midY - diameter / 2,
                          width: diameter, height: diameter)
        let track = NSBezierPath(ovalIn: ring)
        track.lineWidth = thickness
        NSColor.quaternaryLabelColor.setStroke()
        track.stroke()
        guard percentage > 0 else { return }
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let colors: [NSColor] = charging ? [.systemGreen, .systemMint] : [.systemBlue, .systemTeal]
        let center = CGPoint(x: ring.midX, y: ring.midY)
        let radius = diameter / 2
        let start = (isFlipped ? -1.0 : 1.0) * CGFloat.pi / 2
        let direction: CGFloat = isFlipped ? 1 : -1
        let sweep = CGFloat(min(100, percentage)) / 100 * 2 * .pi
        context.saveGState()
        defer { context.restoreGState() }
        context.setLineWidth(thickness)
        if percentage >= 100 {
            context.addEllipse(in: ring)
        } else {
            // Shorten the centerline by the two round caps so 99% still has a gap.
            let cap = min(thickness / (2 * radius), sweep * 0.49)
            context.setLineCap(.round)
            context.addArc(center: center, radius: radius, startAngle: start + direction * cap,
                           endAngle: start + direction * (sweep - cap), clockwise: !isFlipped)
        }
        context.replacePathWithStrokedPath()
        context.clip()
        if NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast {
            NSColor.labelColor.setFill()
            bounds.fill()
        } else {
            NSGradient(colors: colors)?.draw(in: bounds, angle: isFlipped ? -45 : 45)
        }
    }
}
