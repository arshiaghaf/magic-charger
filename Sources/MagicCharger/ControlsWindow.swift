import AppKit
import ServiceManagement
import Sparkle

private final class DashboardWindow: NSWindow {
    var openSettings: (() -> Void)?
    var quitDashboard: (() -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // Accessory apps have no main-menu shortcuts. These must remain
        // reachable even while the Settings page and its buttons are hidden.
        if attachedSheet == nil, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case ",": openSettings?(); return true
            case "q": quitDashboard?(); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class ControlsWindow: NSWindowController, NSWindowDelegate {
    enum Destination: Int { case accessories, settings }
    private let accessoriesPage = DashboardPage()
    private let settingsPage = DashboardPage()
    private let destinationControl = NSSegmentedControl(labels: ["Accessories", "Settings"], trackingMode: .selectOne, target: nil, action: nil)
    private let menuChoices = NSStackView()
    private let footer = NSStackView()
    private let footerSpacer = NSView()
    private let devices: DeviceCards
    let notifications: NotificationControls
    private let help = HelpControls()
    private let general: GeneralControls
    private let glyphToggle = NSButton(checkboxWithTitle: "Device icon", target: nil, action: nil)
    private let percentToggle = NSButton(checkboxWithTitle: "Percentage", target: nil, action: nil)
    private let emojiToggle = NSButton(checkboxWithTitle: "Status emoji", target: nil, action: nil)
    private let preferenceHint = NSTextField(wrappingLabelWithString: "Keep at least one item visible.")
    private let onPreferencesChange: (MenuBarPreferences) -> Void
    private var diagnostic = ""
    var foregroundPresentation = "No foreground presentation callback observed in this process."
    var technicalDetails: String {
        let policy = notifications.readiness?.diagnostic ?? "Notification policy has not been read."
        return [diagnostic, policy, notifications.lastFeedback?.rawValue, foregroundPresentation]
            .compactMap { $0 }.joined(separator: "\n\n")
    }
    private var detailsWindow: NSWindow?
    private var adjustingLayout = false

    init(target: AnyObject, enable: Selector, test: Selector, updates: Selector, loginSettings: Selector, quit: Selector, preferences: MenuBarPreferences, alerts: NotificationPreferences, onChange: @escaping (MenuBarPreferences) -> Void, onAlertsChange: @escaping (NotificationPreferences) -> Void, onLoginChange: @escaping (Bool) -> Void, notificationSettingsReader: NotificationReadiness.Reader? = nil, onDeviceMuteChange: @escaping DeviceCards.MuteChange = { _, _ in }) {
        devices = DeviceCards(onMuteChange: onDeviceMuteChange)
        onPreferencesChange = onChange
        notifications = NotificationControls(target: target, enable: enable, test: test, alerts: alerts, onAlertsChange: onAlertsChange, readSettings: notificationSettingsReader)
        general = GeneralControls(target: target, updates: updates, loginSettings: loginSettings, onLoginChange: onLoginChange)
        let window = DashboardWindow(contentRect: DashboardStyle.initialContentRect,
                              styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
        window.title = "Magic Charger"
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.openSettings = { [weak self] in self?.show(.settings) }
        window.quitDashboard = { [weak target] in
            if let target { NSApp.sendAction(quit, to: target, from: nil) }
        }
        devices.onLayoutChange = { [weak self] in self?.resizeForContent() }
        help.onLayoutChange = { [weak self] in self?.resizeForContent() }
        notifications.onLayoutChange = { [weak self] in self?.resizeForContent() }
        window.center()
        let content = window.contentView!
        destinationControl.target = self
        destinationControl.action = #selector(selectDestination)
        destinationControl.selectedSegment = Destination.accessories.rawValue
        destinationControl.segmentStyle = .rounded
        destinationControl.setAccessibilityLabel("Dashboard section")

        glyphToggle.state = preferences.deviceGlyph ? .on : .off
        percentToggle.state = preferences.percentage ? .on : .off
        emojiToggle.state = preferences.statusEmoji ? .on : .off
        for toggle in [glyphToggle, percentToggle, emojiToggle] {
            toggle.target = self; toggle.action = #selector(changePreferences(_:))
            menuChoices.addArrangedSubview(toggle)
        }
        menuChoices.alignment = .firstBaseline
        menuChoices.spacing = 12
        preferenceHint.textColor = .secondaryLabelColor
        preferenceHint.isHidden = true
        let menuOptions = NSStackView(views: [DashboardStyle.title("Menu Bar"), menuChoices, preferenceHint])
        menuOptions.orientation = .vertical; menuOptions.alignment = .leading; menuOptions.spacing = 8
        settingsPage.append(DashboardStyle.group([menuOptions, notifications.view, general.view]))
        settingsPage.append(help.view)
        footer.alignment = .firstBaseline
        footer.spacing = 12
        for (title, selector) in [("Technical Details…", #selector(showDetails)), ("About", #selector(showAbout))] {
            let button = NSButton(title: title, target: self, action: selector)
            button.bezelStyle = .inline
            footer.addArrangedSubview(button)
        }
        footerSpacer.setContentHuggingPriority(.init(1), for: .horizontal)
        footer.addArrangedSubview(footerSpacer)
        let quitButton = NSButton(title: "Quit Magic Charger", target: target, action: quit)
        quitButton.bezelStyle = .inline
        quitButton.keyEquivalent = "q"; quitButton.keyEquivalentModifierMask = .command
        footer.addArrangedSubview(quitButton)
        settingsPage.append(footer)
        accessoriesPage.append(devices.view)

        let updateStrip = general.availableUpdateView
        let header = NSStackView(views: [destinationControl, updateStrip])
        header.spacing = 10
        header.setContentHuggingPriority(.required, for: .vertical)
        updateStrip.widthAnchor.constraint(equalTo: header.widthAnchor, constant: -40).isActive = true
        header.orientation = .vertical; header.alignment = .centerX
        header.edgeInsets = NSEdgeInsets(top: 8, left: 20, bottom: 6, right: 20)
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
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(readings: [Reading], diagnostic: String, deviceSettings: DeviceSettings? = nil, collectionMessage: String? = nil) {
        self.diagnostic = diagnostic
        if devices.update(readings, settings: deviceSettings, collectionMessage: collectionMessage) {
            accessoriesPage.centersShortContent = devices.showsEmptyState
            resizeForContent()
        }
    }

    func updateLogin(status: SMAppService.Status, feedback: String = "") {
        general.updateLogin(status: status, feedback: feedback)
        resizeForContent()
    }

    func updateAvailability(_ availability: AppUpdateAvailability?) { general.updateAvailability(availability) }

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
    @objc private func selectDestination() {
        guard let destination = Destination(rawValue: destinationControl.selectedSegment) else { return }
        show(destination)
    }

    func show(_ destination: Destination) {
        let oldPage = destination == .settings ? accessoriesPage : settingsPage
        if let responder = window?.firstResponder as? NSView, responder.isDescendant(of: oldPage) {
            window?.makeFirstResponder(destinationControl)
        }
        destinationControl.selectedSegment = destination.rawValue
        accessoriesPage.isHidden = destination != .accessories
        settingsPage.isHidden = destination != .settings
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
        let available = size.width - 86
        let horizontal = menuChoices.arrangedSubviews.reduce(CGFloat(24)) { $0 + $1.fittingSize.width } <= available
        menuChoices.orientation = horizontal ? .horizontal : .vertical
        menuChoices.alignment = horizontal ? .firstBaseline : .leading
        menuChoices.spacing = horizontal ? 12 : 6
        let actionsFit = footer.arrangedSubviews.compactMap { $0 as? NSButton }.reduce(CGFloat(36)) { $0 + $1.fittingSize.width } <= size.width - 56
        footerSpacer.isHidden = !actionsFit
        footer.orientation = actionsFit ? .horizontal : .vertical
        footer.alignment = actionsFit ? .firstBaseline : .leading
        footer.spacing = actionsFit ? 12 : 6
        content.layoutSubtreeIfNeeded()
        (settingsPage.isHidden ? accessoriesPage : settingsPage).fitDocument()
        window.recalculateKeyViewLoop()
    }

    @objc private func showAbout() {
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Magic Charger",
            .applicationVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "Development",
            .credits: NSAttributedString(string: "MIT License · Copyright © 2026 Arshia Ghaf\nLocal accessory charging notifications.")
        ])
    }

    @objc private func changePreferences(_ sender: NSButton) {
        let preferences = MenuBarPreferences(deviceGlyph: glyphToggle.state == .on, percentage: percentToggle.state == .on, statusEmoji: emojiToggle.state == .on)
        guard preferences.isValid else { sender.state = .on; preferenceHint.isHidden = false; resizeForContent(); return }
        if !preferenceHint.isHidden {
            preferenceHint.isHidden = true
            resizeForContent()
        }
        onPreferencesChange(preferences)
    }

    @objc private func showDetails() {
        guard let parent = window else { return }
        let sheet = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 580, height: 360), styleMask: [.titled], backing: .buffered, defer: false)
        sheet.title = "Technical Details"
        let scroll = NSScrollView(frame: NSRect(x: 20, y: 60, width: 540, height: 280)); scroll.hasVerticalScroller = true
        let text = NSTextView(frame: scroll.bounds); text.isEditable = false; text.isSelectable = true; text.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        text.string = technicalDetails; text.textContainerInset = NSSize(width: 8, height: 8); scroll.documentView = text
        let done = NSButton(title: "Done", target: self, action: #selector(closeDetails)); done.keyEquivalent = "\r"; done.frame = NSRect(x: 490, y: 18, width: 70, height: 30)
        sheet.contentView!.addSubview(scroll); sheet.contentView!.addSubview(done)
        detailsWindow = sheet; parent.beginSheet(sheet)
    }
    @objc private func closeDetails() {
        if let sheet = detailsWindow { window?.endSheet(sheet); sheet.orderOut(nil); detailsWindow = nil }
    }
}
