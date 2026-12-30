import AppKit
import UserNotifications

struct NotificationReadiness: Equatable {
    typealias Completion = (NotificationReadiness) -> Void
    typealias Reader = (@escaping Completion) -> Void

    let authorization: UNAuthorizationStatus
    let alerts: UNNotificationSetting
    let style: UNAlertStyle
    let notificationCenter: UNNotificationSetting
    let sound: UNNotificationSetting
    let scheduledDelivery: UNNotificationSetting

    init(authorization: UNAuthorizationStatus, alerts: UNNotificationSetting, style: UNAlertStyle,
         notificationCenter: UNNotificationSetting, sound: UNNotificationSetting, scheduledDelivery: UNNotificationSetting) {
        self.authorization = authorization; self.alerts = alerts; self.style = style
        self.notificationCenter = notificationCenter; self.sound = sound; self.scheduledDelivery = scheduledDelivery
    }

    init(_ settings: UNNotificationSettings) {
        self.init(authorization: settings.authorizationStatus, alerts: settings.alertSetting, style: settings.alertStyle,
            notificationCenter: settings.notificationCenterSetting, sound: settings.soundSetting, scheduledDelivery: settings.scheduledDeliverySetting)
    }

    var canSubmit: Bool { authorization == .authorized || authorization == .provisional }
    var needsPermission: Bool { authorization == .notDetermined }
    var summary: String {
        switch authorization {
        case .notDetermined: return "Enable notifications to get these alerts."
        case .denied: return "Notifications are blocked in System Settings."
        case .provisional: return "Quiet delivery is on. Banners are off."
        case .authorized:
            guard alerts == .enabled else { return alerts == .disabled ? "Banners and alerts are off in macOS." : "Banner and alert availability is unknown." }
            switch style {
            case .banner: return "Banners enabled in macOS."
            case .alert: return "Alerts enabled in macOS."
            case .none: return "Banners and alerts are off in macOS."
            @unknown default: return "Banner and alert availability is unknown."
            }
        default: return "Check notification access in System Settings."
        }
    }
    var detail: String {
        guard canSubmit else { return "Notifications are optional. You choose which alerts to enable." }
        func state(_ setting: UNNotificationSetting) -> String {
            switch setting { case .enabled: return "on"; case .disabled: return "off"; case .notSupported: return "unavailable"; @unknown default: return "unknown" }
        }
        let scheduled = scheduledDelivery == .enabled ? " Scheduled delivery may delay alerts." : ""
        return "Notification Center: \(state(notificationCenter)) · Sound: \(state(sound)).\(scheduled) Focus and screen sharing may suppress presentation."
    }
    var diagnostic: String {
        func setting(_ value: UNNotificationSetting) -> String {
            switch value { case .enabled: return "enabled"; case .disabled: return "disabled"; case .notSupported: return "not supported"; @unknown default: return "unknown" }
        }
        let authorization: String
        switch self.authorization {
        case .authorized: authorization = "authorized"
        case .provisional: authorization = "provisional (quiet delivery)"
        case .denied: authorization = "denied"
        case .notDetermined: authorization = "not requested"
        default: authorization = "other"
        }
        let style: String
        switch self.style { case .banner: style = "banner"; case .alert: style = "alert"; case .none: style = "none"; @unknown default: style = "unknown" }
        return "Notification policy: authorization=\(authorization); alerts=\(setting(alerts)); style=\(style); Notification Center=\(setting(notificationCenter)); sound=\(setting(sound)); scheduled delivery=\(setting(scheduledDelivery))."
    }
}

protocol NotificationSettingsReading: AnyObject {
    func readNotificationReadiness(_ completion: @escaping NotificationReadiness.Completion)
}

extension AppDelegate: NotificationSettingsReading {
    func readNotificationReadiness(_ completion: @escaping NotificationReadiness.Completion) {
        center.getNotificationSettings { completion(NotificationReadiness($0)) }
    }
}

final class NotificationControls: NSObject {
    let view: NSStackView
    private let notificationLabel = NSTextField(wrappingLabelWithString: "Checking permission…")
    private let enableButton: NSButton
    private let testButton: NSButton
    private let feedback = NSTextField(wrappingLabelWithString: "")
    private var alertToggles: [AlertKind: NSSwitch] = [:]
    private let readSettings: NotificationReadiness.Reader
    private(set) var readiness: NotificationReadiness?
    private(set) var lastFeedback: NotificationFeedback?
    private var settingsGeneration = 0
    var onLayoutChange: (() -> Void)?
    private let onAlertsChange: (NotificationPreferences) -> Void

    init(target: AnyObject, enable: Selector, test: Selector, alerts: NotificationPreferences,
         onAlertsChange: @escaping (NotificationPreferences) -> Void,
         readSettings: NotificationReadiness.Reader? = nil) {
        self.onAlertsChange = onAlertsChange
        self.readSettings = readSettings ?? { [weak target] completion in
            (target as? NotificationSettingsReading)?.readNotificationReadiness(completion)
        }
        enableButton = NSButton(title: "Settings…", target: target, action: enable)
        testButton = NSButton(title: "Send Test", target: target, action: test)
        testButton.isEnabled = false
        enableButton.keyEquivalent = "e"; enableButton.keyEquivalentModifierMask = .command
        testButton.keyEquivalent = "t"; testButton.keyEquivalentModifierMask = .command
        enableButton.setAccessibilityLabel("Notification Settings")
        enableButton.setAccessibilityHelp("Request notification permission or open notification settings in macOS.")
        testButton.setAccessibilityHelp("Send one test notification without changing charging data.")

        let heading = DashboardStyle.sectionHeading("Notifications", symbol: "bell.badge", detail: notificationLabel)
        let options = NSStackView()
        options.orientation = .vertical
        options.alignment = .leading
        options.spacing = DashboardStyle.rowGap
        for kind in AlertKind.allCases {
            let toggle = NSSwitch()
            toggle.controlSize = .regular
            toggle.state = alerts.allows(kind) ? .on : .off
            toggle.setAccessibilityLabel(kind.title)
            alertToggles[kind] = toggle

            let label = DashboardStyle.settingLabel(kind.label)
            var controls: [NSView] = []
            if let threshold = kind.threshold {
                let value = NSTextField(labelWithString: "\(threshold)%")
                let font = NSFont.monospacedDigitSystemFont(ofSize: 14, weight: .medium)
                value.font = font
                value.attributedStringValue = DashboardStyle.percentage(value.stringValue, font: font)
                value.setAccessibilityElement(false)
                value.alignment = .right
                value.widthAnchor.constraint(greaterThanOrEqualToConstant: DashboardStyle.trailingControlWidth).isActive = true
                controls.append(value)
            }
            controls.append(toggle)
            let row = DashboardStyle.settingRow(label: label, controls: controls)
            options.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: options.widthAnchor).isActive = true
        }
        options.setAccessibilityElement(true)
        options.setAccessibilityRole(.group)
        options.setAccessibilityLabel("Charging alerts")

        for button in [enableButton, testButton] {
            button.controlSize = .large
            button.font = .systemFont(ofSize: 13, weight: .medium)
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        DashboardStyle.styleAction(enableButton)
        let actions = DashboardStyle.settingRow(label: NSView(), controls: [enableButton, testButton])
        for field in [notificationLabel, feedback] {
            field.font = .systemFont(ofSize: 13)
            field.textColor = .secondaryLabelColor
        }
        feedback.isHidden = true
        view = NSStackView(views: [heading, options, actions, feedback])
        view.orientation = .vertical
        view.alignment = .leading
        view.spacing = 8
        view.setCustomSpacing(DashboardStyle.headingGap, after: heading)
        view.setCustomSpacing(10, after: options)
        super.init()
        for toggle in alertToggles.values { toggle.target = self; toggle.action = #selector(changeAlerts) }
        NSLayoutConstraint.activate([
            options.widthAnchor.constraint(equalTo: view.widthAnchor),
            actions.widthAnchor.constraint(equalTo: view.widthAnchor),
            heading.widthAnchor.constraint(equalTo: view.widthAnchor),
            feedback.widthAnchor.constraint(equalTo: view.widthAnchor)
        ])
    }

    var hasEnabledAlerts: Bool { alertToggles.values.contains { $0.state == .on } }
    var deliverySummary: String { notificationLabel.stringValue }

    func revealActions() {
        view.window?.makeFirstResponder(enableButton)
        enableButton.scrollToVisible(enableButton.bounds.insetBy(dx: -8, dy: -12))
    }

    func showFeedback(_ result: NotificationFeedback?) {
        lastFeedback = result
        let message = result?.inlineMessage ?? ""
        guard feedback.stringValue != message else { return }
        feedback.stringValue = message
        feedback.isHidden = message.isEmpty
        onLayoutChange?()
    }

    func refreshSettings() {
        settingsGeneration += 1
        let generation = settingsGeneration
        readSettings { [weak self] readiness in
            DispatchQueue.main.async {
                guard let self = self, generation == self.settingsGeneration else { return }
                self.apply(readiness)
            }
        }
    }

    func apply(_ readiness: NotificationReadiness) {
        guard readiness != self.readiness else { return }
        // Keep the diagnostic history, but retire obsolete permission hints.
        if let previous = self.readiness, previous.authorization != readiness.authorization,
           let lastFeedback, [.testNeedsPermission, .testBlocked, .openSettings, .permissionFailed].contains(lastFeedback) {
            feedback.stringValue = ""
            feedback.isHidden = true
        }
        self.readiness = readiness
        notificationLabel.stringValue = readiness.summary
        if readiness.scheduledDelivery == .enabled && readiness.canSubmit {
            notificationLabel.stringValue += " Scheduled delivery may delay alerts."
        }
        notificationLabel.toolTip = readiness.detail
        notificationLabel.setAccessibilityHelp(readiness.detail)
        enableButton.title = readiness.needsPermission ? "Enable Notifications…" : "System Settings…"
        enableButton.setAccessibilityLabel(readiness.needsPermission ? "Enable Notifications" : "Notification Settings")
        testButton.isEnabled = readiness.canSubmit
        onLayoutChange?()
    }

    @objc private func changeAlerts() {
        defer { onLayoutChange?() }
        onAlertsChange(NotificationPreferences(started: alertToggles[.started]?.state == .on,
            soon: alertToggles[.soon]?.state == .on, target: alertToggles[.target]?.state == .on,
            full: alertToggles[.full]?.state == .on))
    }
}
