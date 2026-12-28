import AppKit
import UserNotifications

extension AppDelegate {
    func submitNotification(_ content: UNMutableNotificationContent, selection: SelectedAlert, identifier: String) {
        let reading = selection.reading, kind = selection.kind
        let ticket = lifecycle.ticket(for: selection)
        let requestToken = alertSettings.token(kind)
        let deviceToken = deviceSettings.revision(for: reading.id)
        let delivery = AlertDelivery(authorize: { callback in
            self.center.getNotificationSettings { settings in
                callback(settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional)
            }
        }, schedule: { DispatchQueue.main.async(execute: $0) })
        delivery.submit(isValid: {
            self.alertSettings.canSubmit(kind, token: requestToken) &&
            !self.deviceSettings.isMuted(reading.id) && self.deviceSettings.revision(for: reading.id) == deviceToken &&
            self.lifecycle.validates(ticket, now: Date())
        }, send: { completion in
            self.center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil)) { completion($0 == nil) }
        }, feedback: { message in
            self.controls.notifications.showFeedback(message)
        })
    }
    func notify(_ selection: SelectedAlert) {
        let reading = selection.reading
        let copy: NotificationCopy
        let identifier: String
        let prefix = selection.kind.notificationIdentifierPrefix
        if let threshold = selection.kind.threshold {
            copy = NotificationCopy.milestone(name: reading.name, percent: reading.percent, threshold: threshold)
            identifier = prefix + reading.id
        } else {
            guard let percent = reading.percent, (0...100).contains(percent) else { return }
            copy = NotificationCopy.started(name: reading.name, percent: percent)
            identifier = prefix + reading.id + "-" + UUID().uuidString
        }
        let content = UNMutableNotificationContent()
        content.title = copy.title
        content.body = copy.body
        content.sound = .default
        submitNotification(content, selection: selection, identifier: identifier)
    }
    func updateAlertPreferences(_ preferences: NotificationPreferences) {
        let disabled = AlertKind.allCases.filter { !preferences.allows($0) }
        alertSettings.update(preferences); preferences.save(.standard)
        center.getPendingNotificationRequests { requests in
            let identifiers = requests.filter { request in
                disabled.contains { kind in
                    request.identifier.hasPrefix(kind.notificationIdentifierPrefix)
                }
            }.map { $0.identifier }
            self.center.removePendingNotificationRequests(withIdentifiers: identifiers)
        }
        refresh()
    }
    @objc func testNotification() {
        // User-triggered test only. Never inject a battery sample or touch dedup state.
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
                DispatchQueue.main.async {
                    self.controls.notifications.showFeedback(settings.authorizationStatus == .notDetermined
                        ? .testNeedsPermission : .testBlocked)
                    self.controls.notifications.refreshSettings()
                }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = "Magic Charger — Test Notification"
            content.body = "This is a user-requested notification test. No battery threshold was crossed."
            content.sound = .default
            self.center.add(UNNotificationRequest(identifier: "test-" + UUID().uuidString, content: content, trigger: nil)) { error in
                DispatchQueue.main.async {
                    self.controls.notifications.showFeedback(error == nil ? .testSubmitted : .testFailed)
                }
            }
        }
    }
    @objc func permissions() {
        center.getNotificationSettings { settings in
            if settings.authorizationStatus == .notDetermined {
                self.center.requestAuthorization(options: [.alert, .sound]) { _, error in
                    DispatchQueue.main.async {
                        self.controls.notifications.showFeedback(error == nil ? nil : .permissionFailed)
                        self.controls.notifications.refreshSettings()
                    }
                }
            } else {
                DispatchQueue.main.async {
                    self.controls.notifications.showFeedback(.openSettings)
                    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: "/System/Applications/System Settings.app"), configuration: NSWorkspace.OpenConfiguration()) { _, error in
                        if error != nil { DispatchQueue.main.async { self.controls.notifications.showFeedback(.settingsFailed) } }
                    }
                }
            }
        }
    }
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
        DispatchQueue.main.async {
            self.controls.foregroundPresentation = "Foreground delegate ran: requested banner, Notification Center and sound for \(notification.request.identifier.hasPrefix("test-") ? "test" : "automatic") notification."
        }
    }
}
