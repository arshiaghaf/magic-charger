struct NotificationCopy {
    let title: String
    let body: String

    static func started(name: String, percent: Int) -> Self {
        Self(title: "\(name) started charging", body: "Currently at \(percent)%")
    }

    static func milestone(name: String, percent: Int?, threshold: Int) -> Self {
        switch threshold {
        case 78:
            return Self(title: "\(name) reached 78%", body: "Get ready to unplug soon.")
        case 80:
            return Self(title: "\(name) reached 80%", body: "Unplug to preserve battery life.")
        case 100:
            return Self(title: "\(name) is fully charged",
                body: "You can leave it plugged in. There’s no need to unplug right away.")
        default:
            return Self(title: "\(name) reached \(threshold)%",
                body: "Battery is currently \(percent ?? threshold)%. You can unplug it when convenient.")
        }
    }
}

enum NotificationFeedback: String {
    case testNeedsPermission = "Test not sent. Click Enable Notifications and answer the macOS prompt first."
    case testBlocked = "Test not sent. Allow notifications for Magic Charger in Notification Settings."
    case testSubmitted = "Test submitted to macOS. Submission does not confirm a banner or sound. Check Notification Center and macOS settings."
    case testFailed = "Test submission failed. Check notification settings."
    case permissionFailed = "Notification permission request failed. See System Settings > Notifications."
    case openSettings = "Open Notifications in System Settings and select Magic Charger."
    case settingsFailed = "System Settings could not be opened. Open Notifications manually."
    case automaticCanceled = "Automatic alert canceled: charging evidence or notification choice changed."
    case automaticBlocked = "Automatic alert not submitted: notification permission unavailable."
    case automaticSubmitted = "Automatic notification submitted to macOS."
    case automaticFailed = "Automatic notification submission failed; check notification settings."

    var inlineMessage: String? {
        switch self {
        case .automaticCanceled, .automaticBlocked, .automaticSubmitted: return nil
        default: return rawValue
        }
    }
}
