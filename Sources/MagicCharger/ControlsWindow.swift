import AppKit
import ServiceManagement
import Sparkle

private final class DashboardWindow: NSWindow {
    var openAccessories: (() -> Void)?
    var openSettings: (() -> Void)?
    var quitDashboard: (() -> Void)?

    override func animationResizeTime(_ newFrame: NSRect) -> TimeInterval { 0.18 }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // Accessory apps have no main-menu shortcuts. These must remain
        // reachable even while the Settings page and its buttons are hidden.
        if attachedSheet == nil, event.modifierFlags.intersection([.command, .shift, .control, .option]) == .command {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "1": openAccessories?(); return true
            case ",": openSettings?(); return true
            case "w": performClose(nil); return true
            case "m": performMiniaturize(nil); return true
            case "q": quitDashboard?(); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class ControlsWindow: NSWindowController, NSWindowDelegate, NSToolbarDelegate {
    enum Destination: Int { case accessories, settings }
    private let accessoriesPage = DashboardPage()
    private let settingsPage = DashboardPage()
    private static let navigationIdentifier = NSToolbarItem.Identifier("dashboard.navigation")
    private var navigationItem: NSToolbarItemGroup?
    private let header = NSStackView()
    private let destinationControl = NSSegmentedControl(labels: ["Accessories", "Settings"], trackingMode: .selectOne, target: nil, action: nil)
    private let alertSummary = NSTextField(wrappingLabelWithString: "Checking notification settings…")
    private var alertPanel: NSBox!
    private let menuPreview = MenuBarPreview()
    private let menuChoices = NSStackView()
    private let footer = NSStackView()
    private let footerSpacer = NSView()
    private let devices: DeviceCards
    let notifications: NotificationControls
    private let help = HelpControls()
    private let general: GeneralControls
    private let glyphToggle = NSSwitch()
    private let percentToggle = NSSwitch()
    private let emojiToggle = NSSwitch()
    private let preferenceHint = NSTextField(wrappingLabelWithString: "Choose at least one item for the menu bar.")
    private let onPreferencesChange: (MenuBarPreferences) -> Void
    private var diagnostic = ""
    var foregroundPresentation = "No foreground presentation callback observed in this process."
    var technicalDetails: String {
        let policy = notifications.readiness?.diagnostic ?? "Notification policy has not been read."
        return [diagnostic, policy, notifications.lastFeedback?.rawValue, foregroundPresentation]
            .compactMap { $0 }.joined(separator: "\n\n")
    }
    private var adjustingLayout = false
    private var preferredSize: NSSize?
    private var dashboardHeight: CGFloat = 0

    init(target: AnyObject, enable: Selector, test: Selector, updates: Selector, loginSettings: Selector, quit: Selector, preferences: MenuBarPreferences, alerts: NotificationPreferences, onChange: @escaping (MenuBarPreferences) -> Void, onAlertsChange: @escaping (NotificationPreferences) -> Void, onLoginChange: @escaping (Bool) -> Void, notificationSettingsReader: NotificationReadiness.Reader? = nil, onDeviceMuteChange: @escaping DeviceCards.MuteChange = { _, _ in }) {
        devices = DeviceCards(onMuteChange: onDeviceMuteChange)
        onPreferencesChange = onChange
        notifications = NotificationControls(target: target, enable: enable, test: test, alerts: alerts, onAlertsChange: onAlertsChange, readSettings: notificationSettingsReader)
        general = GeneralControls(target: target, updates: updates, loginSettings: loginSettings, onLoginChange: onLoginChange)
        let window = DashboardWindow(contentRect: DashboardStyle.initialContentRect,
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Magic Charger"
        window.isReleasedWhenClosed = false
        window.backgroundColor = DashboardStyle.windowBackground
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        super.init(window: window)
        window.openAccessories = { [weak self] in self?.show(.accessories) }
        window.openSettings = { [weak self] in self?.show(.settings) }
        window.quitDashboard = { [weak target] in
            if let target { NSApp.sendAction(quit, to: target, from: nil) }
        }
        devices.onLayoutChange = { [weak self] in self?.resizeForContent() }
        help.onLayoutChange = { [weak self] in
            guard let self else { return }
            self.resizeForContent()
            self.settingsPage.revealSection(self.help.view)
        }
        notifications.onLayoutChange = { [weak self] in
            self?.updateAlertSummary()
            self?.resizeForContent()
        }
        window.center()
        let content = window.contentView!
        destinationControl.target = self
        destinationControl.action = #selector(selectDestination)
        destinationControl.selectedSegment = Destination.accessories.rawValue
        destinationControl.segmentStyle = .rounded
        destinationControl.controlSize = .large
        destinationControl.setAccessibilityLabel("Dashboard section")

        glyphToggle.state = preferences.deviceGlyph ? .on : .off
        percentToggle.state = preferences.percentage ? .on : .off
        emojiToggle.state = preferences.statusEmoji ? .on : .off
        menuChoices.orientation = .vertical
        menuChoices.alignment = .leading
        menuChoices.spacing = DashboardStyle.rowGap
        for (title, toggle) in [("Device icon", glyphToggle), ("Percentage", percentToggle), ("Status emoji", emojiToggle)] {
            toggle.target = self; toggle.action = #selector(changePreferences(_:))
            toggle.setAccessibilityLabel(title)
            let label = DashboardStyle.settingLabel(title)
            label.setAccessibilityHidden(true)
            let row = DashboardStyle.settingRow(label: label, controls: [toggle])
            menuChoices.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: menuChoices.widthAnchor).isActive = true
        }
        preferenceHint.textColor = .secondaryLabelColor
        preferenceHint.isHidden = true
        let menuHint = NSTextField(wrappingLabelWithString: "Only visible while charging.")
        let menuHeading = DashboardStyle.sectionHeading("Menu Bar", symbol: "menubar.rectangle", detail: menuHint)
        menuPreview.update(preferences: preferences)
        let menuOptions = NSStackView(views: [menuHeading, menuPreview, menuChoices, preferenceHint])
        menuOptions.orientation = .vertical
        menuOptions.alignment = .leading
        menuOptions.spacing = DashboardStyle.headingGap
        for item in [menuHeading, menuPreview, menuChoices, preferenceHint] {
            item.widthAnchor.constraint(equalTo: menuOptions.widthAnchor).isActive = true
        }
        for section in [menuOptions, notifications.view, general.view, help.view] {
            settingsPage.appendPanel(section)
        }
        footer.alignment = .centerY
        footer.spacing = DashboardStyle.columnGap
        for (title, selector) in [("Technical Details…", #selector(showDetails)), ("About", #selector(showAbout))] {
            let button = HoverButton(title: title, target: self, action: selector)
            button.isBordered = false
            button.contentTintColor = .secondaryLabelColor
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 28).isActive = true
            footer.addArrangedSubview(button)
        }
        footer.addArrangedSubview(footerSpacer)
        footerSpacer.setContentHuggingPriority(.init(1), for: .horizontal)
        let quitButton = NSButton(title: "Quit Magic Charger", target: target, action: quit)
        quitButton.controlSize = .large
        quitButton.keyEquivalent = "q"; quitButton.keyEquivalentModifierMask = .command
        footer.addArrangedSubview(quitButton)
        footer.edgeInsets = NSEdgeInsets(top: 0, left: 16, bottom: 0, right: 16)
        settingsPage.append(footer)
        accessoriesPage.appendPanel(devices.view)
        let manage = NSButton(title: "Manage", target: self, action: #selector(manageAlerts))
        DashboardStyle.styleAction(manage)
        manage.setAccessibilityLabel("Manage charging alerts")
        alertSummary.textColor = .secondaryLabelColor
        let labels = NSStackView(views: [DashboardStyle.title("Charging alerts"), alertSummary])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 4
        alertSummary.widthAnchor.constraint(equalTo: labels.widthAnchor).isActive = true
        let alertRow = DashboardStyle.settingRow(label: labels, controls: [manage])
        alertPanel = accessoriesPage.appendPanel(alertRow)
        alertPanel.isHidden = true

        let updateStrip = general.availableUpdateView
        if #available(macOS 26, *) {
            let navigation = NSToolbar(identifier: "dashboard.toolbar")
            navigation.delegate = self
            navigation.allowsUserCustomization = false
            navigation.allowsDisplayModeCustomization = false
            navigation.displayMode = .iconOnly
            navigation.centeredItemIdentifiers = [Self.navigationIdentifier]
            window.titleVisibility = .hidden
            window.toolbarStyle = .unified
            window.toolbar = navigation
        } else {
            header.addArrangedSubview(destinationControl)
        }
        header.addArrangedSubview(updateStrip)
        header.isHidden = navigationItem != nil && updateStrip.isHidden
        header.spacing = 10
        header.setContentHuggingPriority(.required, for: .vertical)
        updateStrip.widthAnchor.constraint(equalTo: header.widthAnchor, constant: -2 * DashboardStyle.outerInset).isActive = true
        header.orientation = .vertical; header.alignment = .centerX
        header.edgeInsets = NSEdgeInsets(top: 10, left: DashboardStyle.outerInset, bottom: 8, right: DashboardStyle.outerInset)
        let pages = NSView()
        for page in [accessoriesPage, settingsPage] {
            page.translatesAutoresizingMaskIntoConstraints = false
            pages.addSubview(page)
            NSLayoutConstraint.activate([
                page.leadingAnchor.constraint(equalTo: pages.leadingAnchor), page.trailingAnchor.constraint(equalTo: pages.trailingAnchor),
                page.topAnchor.constraint(equalTo: pages.topAnchor), page.bottomAnchor.constraint(equalTo: pages.bottomAnchor)
            ])
        }
        settingsPage.isHidden = true
        let shell = NSStackView(views: [header, pages])
        shell.orientation = .vertical; shell.alignment = .leading; shell.spacing = 0
        shell.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(shell)
        NSLayoutConstraint.activate([
            header.widthAnchor.constraint(equalTo: shell.widthAnchor), pages.widthAnchor.constraint(equalTo: shell.widthAnchor),
            shell.leadingAnchor.constraint(equalTo: content.leadingAnchor), shell.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            shell.topAnchor.constraint(equalTo: content.topAnchor), shell.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        window.contentMinSize = NSSize(width: 360, height: 300)
        window.autorecalculatesKeyViewLoop = true
        window.delegate = self
        general.onLayoutChange = { [weak self] in self?.resizeForContent() }
        resizeForContent()
        preferredSize = window.frame.size
        dashboardHeight = window.frame.height
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(readings: [Reading], diagnostic: String, deviceSettings: DeviceSettings? = nil, collectionMessage: String? = nil) {
        self.diagnostic = diagnostic
        menuPreview.update(readings: readings)
        if devices.update(readings, settings: deviceSettings, collectionMessage: collectionMessage) {
            alertPanel.isHidden = readings.isEmpty
            accessoriesPage.centersShortContent = devices.showsEmptyState
            resizeForContent()
        }
    }

    private func updateAlertSummary() {
        guard let readiness = notifications.readiness else { return }
        if !notifications.hasEnabledAlerts {
            alertSummary.stringValue = "All charging alerts are off."
        } else if readiness.needsPermission {
            alertSummary.stringValue = "Enable notifications to receive reminders."
        } else {
            alertSummary.stringValue = notifications.deliverySummary
        }
    }

    @objc private func manageAlerts() {
        show(.settings)
        settingsPage.revealSection(notifications.view)
        notifications.revealActions()
    }

    func updateLogin(status: SMAppService.Status, feedback: String = "") {
        general.updateLogin(status: status, feedback: feedback)
        resizeForContent()
    }

    func updateAvailability(_ availability: AppUpdateAvailability?) {
        // Reveal the header before General's layout callback measures the
        // update strip; otherwise it has no space until the next poll.
        if navigationItem != nil { header.isHidden = availability == nil }
        general.updateAvailability(availability)
    }

    func configureUpdates(_ controller: SPUStandardUpdaterController) {
        general.configureUpdates(controller)
        resizeForContent()
    }

    func updateFeedbackForUpdates(_ message: String) {
        general.updateFeedbackForUpdates(message)
        resizeForContent()
    }

    static func boundedContentHeight(requested: CGFloat, visible: CGFloat, chrome: CGFloat) -> CGFloat {
        min(requested, max(1, visible - chrome - 40))
    }

    func windowDidBecomeKey(_ notification: Notification) { notifications.refreshSettings() }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [Self.navigationIdentifier] }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [Self.navigationIdentifier] }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard identifier == Self.navigationIdentifier else { return nil }
        if let navigationItem { return navigationItem }
        let item = NSToolbarItemGroup(itemIdentifier: identifier, titles: ["Accessories", "Settings"],
            selectionMode: .selectOne, labels: nil, target: self, action: #selector(selectToolbarDestination(_:)))
        item.label = "Dashboard section"
        item.paletteLabel = "Dashboard section"
        item.autovalidates = false
        item.controlRepresentation = .expanded
        item.selectedIndex = Destination.accessories.rawValue
        navigationItem = item
        return item
    }

    @objc private func selectToolbarDestination(_ sender: NSToolbarItemGroup) {
        guard let destination = Destination(rawValue: sender.selectedIndex) else { return }
        show(destination)
    }

    @objc private func selectDestination() {
        guard let destination = Destination(rawValue: destinationControl.selectedSegment) else { return }
        show(destination)
    }

    func show(_ destination: Destination) {
        let switching = settingsPage.isHidden == (destination == .settings)
        let oldPage = destination == .settings ? accessoriesPage : settingsPage
        if let responder = window?.firstResponder as? NSView, responder.isDescendant(of: oldPage) {
            window?.makeFirstResponder(navigationItem?.view ?? destinationControl)
        }
        destinationControl.selectedSegment = destination.rawValue
        navigationItem?.selectedIndex = destination.rawValue
        accessoriesPage.isHidden = destination != .accessories
        settingsPage.isHidden = destination != .settings
        resizeForContent()
        if switching { fitDestination(destination) }
    }

    // Only explicit navigation can change the default height. Stop managing
    // it as soon as the user sizes the window, including zoom and tiling.
    func windowWillStartLiveResize(_ notification: Notification) { preferredSize = nil }

    private func fitDestination(_ destination: Destination) {
        guard let window, let preferredSize, !window.inLiveResize else { return }
        guard window.frame.size == preferredSize else {
            self.preferredSize = nil
            return
        }
        var frame = window.frame
        let top = frame.maxY
        var height = dashboardHeight
        if destination == .settings {
            let chrome = frame.height - settingsPage.contentSize.height
            let visible = window.screen?.visibleFrame ?? .zero
            let available = top - visible.minY - 16
            // Help and longer feedback can scroll without increasing the default
            // beyond a full page of ordinary settings.
            let target = min(806, settingsPage.naturalHeight) + chrome
            height = max(height, min(target, available))
        }
        frame.size.height = height
        frame.origin.y = top - height
        guard frame != window.frame else { return }
        let animate = window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        window.setFrame(frame, display: true, animate: animate)
        self.preferredSize = window.frame.size
        resizeForContent()
    }

    func windowDidResize(_ notification: Notification) { resizeForContent() }
    func windowDidChangeScreen(_ notification: Notification) { resizeForContent() }

    private func resizeForContent() {
        guard !adjustingLayout, let window, let content = window.contentView else { return }
        adjustingLayout = true
        defer { adjustingLayout = false }
        let chrome = window.frame.height - window.contentLayoutRect.height
        let visible = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 540, height: 700)
        let maxWidth = max(1, visible.width - 40)
        let maxHeight = Self.boundedContentHeight(requested: .greatestFiniteMagnitude, visible: visible.height, chrome: chrome)
        window.contentMinSize = NSSize(width: min(360, maxWidth), height: min(300, maxHeight))
        window.contentMaxSize = NSSize(width: maxWidth, height: maxHeight)
        // Telemetry, permissions and update discovery must never resize a window
        // around its user. Only shrink it when a smaller display requires it.
        let old = window.contentLayoutRect.size
        let size = NSSize(width: min(old.width, maxWidth), height: min(old.height, maxHeight))
        if size != old { window.setContentSize(size) }
        if let screen = window.screen, !window.inLiveResize {
            let frame = window.constrainFrameRect(window.frame, to: screen)
            if frame != window.frame { window.setFrame(frame, display: false) }
        }
        devices.updateLayout(availableWidth: size.width - 2 * DashboardStyle.outerInset)
        let actionsFit = footer.arrangedSubviews.compactMap { $0 as? NSButton }.reduce(CGFloat(68)) { $0 + $1.fittingSize.width } <= settingsPage.contentSize.width - 2 * DashboardStyle.pageInset
        footerSpacer.isHidden = !actionsFit
        footer.orientation = actionsFit ? .horizontal : .vertical
        footer.alignment = actionsFit ? .centerY : .leading
        footer.spacing = actionsFit ? 12 : 6
        content.layoutSubtreeIfNeeded()
        (settingsPage.isHidden ? accessoriesPage : settingsPage).fitDocument()
        window.recalculateKeyViewLoop()
    }

    @objc private func showAbout() { presentInformation() }

    @objc private func showDetails() { presentInformation(report: technicalDetails) }

    private func presentInformation(report: String? = nil) {
        guard let window, window.attachedSheet == nil else { return }
        let sheet = InformationSheet(parent: window, report: report)
        window.beginSheet(sheet)
    }

    @objc private func changePreferences(_ sender: NSSwitch) {
        let preferences = MenuBarPreferences(deviceGlyph: glyphToggle.state == .on, percentage: percentToggle.state == .on, statusEmoji: emojiToggle.state == .on)
        guard preferences.isValid else { sender.state = .on; preferenceHint.isHidden = false; resizeForContent(); return }
        if !preferenceHint.isHidden {
            preferenceHint.isHidden = true
            resizeForContent()
        }
        menuPreview.update(preferences: preferences)
        onPreferencesChange(preferences)
    }
}
