struct NotificationCopy {
    let title: String
    let body: String

    static func started(name: String, percent: Int) -> Self {
        Self(title: "\(name) started charging", body: "Currently at \(percent)%")
    }

    static func milestone(name: String, percent: Int?, threshold: Int) -> Self {
        switch threshold {
        case 78:
            return Self(title: "\(name) reached 78%", body: "Almost at 80%. You can unplug soon.")
        case 80:
            return Self(title: "\(name) reached 80%", body: "You can unplug now.")
        case 100:
            return Self(title: "\(name) is fully charged",
                body: "You can unplug whenever you’re ready.")
        default:
            return Self(title: "\(name) reached \(threshold)%",
                body: "Battery is currently \(percent ?? threshold)%. You can unplug it when convenient.")
        }
    }
}

enum NotificationFeedback: String {
    case testNeedsPermission = "Test not sent. Choose Enable Notifications, then allow alerts."
    case testBlocked = "Test not sent. Allow notifications for Magic Charger in Notification Settings."
    case testSubmitted = "Test submitted to macOS. Check Notification Center if you don’t see a banner or hear a sound."
    case testFailed = "Couldn’t send the test. Check Notifications in System Settings."
    case permissionFailed = "The permission request failed. Open Notifications in System Settings."
    case openSettings = "Open Notifications in System Settings and select Magic Charger."
    case settingsFailed = "System Settings could not be opened. Open Notifications manually."
    case automaticCanceled = "Automatic alert canceled: charging evidence or notification choice changed."
    case automaticBlocked = "Automatic alert not submitted: notification permission unavailable."
    case automaticSubmitted = "Automatic notification submitted to macOS."
    case automaticFailed = "Couldn’t send a charging alert. Check Notifications in System Settings."

    var inlineMessage: String? {
        switch self {
        case .automaticCanceled, .automaticBlocked, .automaticSubmitted: return nil
        default: return rawValue
        }
    }
}
