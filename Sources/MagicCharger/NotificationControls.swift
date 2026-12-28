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
        case .notDetermined: return "Permission hasn’t been requested."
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
        default: return "Notification permission unavailable · Open Notification Settings."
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

        let heading = NSTextField(labelWithString: "Notifications")
        heading.font = .preferredFont(forTextStyle: .headline)
        let options = NSStackView()
        options.orientation = .vertical
        options.alignment = .leading
        options.spacing = 0
        for kind in AlertKind.allCases {
            let toggle = NSSwitch()
            toggle.controlSize = .small
            toggle.state = alerts.allows(kind) ? .on : .off
            toggle.setAccessibilityLabel(kind.title)
            alertToggles[kind] = toggle

            let label = NSTextField(wrappingLabelWithString: kind.label)
            label.font = .preferredFont(forTextStyle: .body)
            label.setAccessibilityElement(false) // The switch includes the label and threshold.
            let spacer = NSView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            let row = NSStackView(views: [label, spacer])
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 8
            if let threshold = kind.threshold {
                let value = NSTextField(labelWithString: "\(threshold)%")
                value.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
                value.textColor = .secondaryLabelColor
                value.setAccessibilityElement(false)
                row.addArrangedSubview(value)
            }
            row.addArrangedSubview(toggle)
            options.addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: options.widthAnchor).isActive = true
            row.heightAnchor.constraint(greaterThanOrEqualToConstant: 29).isActive = true
        }
        options.setAccessibilityElement(true)
        options.setAccessibilityRole(.group)
        options.setAccessibilityLabel("Charging alerts")

        let actions = NSStackView(views: [enableButton, testButton])
        actions.orientation = .horizontal
        actions.alignment = .firstBaseline
        actions.spacing = 8
        for field in [notificationLabel, feedback] {
            field.font = .preferredFont(forTextStyle: .subheadline)
            field.textColor = .secondaryLabelColor
        }
        feedback.isHidden = true
        view = NSStackView(views: [heading, options, notificationLabel, actions, feedback])
        view.orientation = .vertical
        view.alignment = .leading
        view.spacing = 7
        view.setCustomSpacing(12, after: options)
        super.init()
        for toggle in alertToggles.values { toggle.target = self; toggle.action = #selector(changeAlerts) }
        NSLayoutConstraint.activate([
            options.widthAnchor.constraint(equalTo: view.widthAnchor),
            notificationLabel.widthAnchor.constraint(equalTo: view.widthAnchor),
            feedback.widthAnchor.constraint(equalTo: view.widthAnchor)
        ])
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
        self.readiness = readiness
        notificationLabel.stringValue = readiness.summary
        if readiness.scheduledDelivery == .enabled && readiness.canSubmit {
            notificationLabel.stringValue += " Scheduled delivery may delay alerts."
        }
        notificationLabel.toolTip = readiness.detail
        notificationLabel.setAccessibilityHelp(readiness.detail)
        enableButton.title = readiness.needsPermission ? "Enable…" : "Settings…"
        enableButton.setAccessibilityLabel(readiness.needsPermission ? "Enable Notifications" : "Notification Settings")
        testButton.isEnabled = readiness.canSubmit
        onLayoutChange?()
    }

    @objc private func changeAlerts() {
        onAlertsChange(NotificationPreferences(started: alertToggles[.started]?.state == .on,
            soon: alertToggles[.soon]?.state == .on, target: alertToggles[.target]?.state == .on,
            full: alertToggles[.full]?.state == .on))
    }
}
