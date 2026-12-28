import AppKit
import Sparkle

/// Owns one updater for the lifetime of the menu-bar app. Unconfigured source
/// builds can browse releases but never schedule checks or install updates.
final class AppUpdates: NSObject, SPUStandardUserDriverDelegate {
    private(set) var controller: SPUStandardUpdaterController?
    var onReminder: ((String) -> Void)?

    static func isConfigured(_ info: [String: Any]?) -> Bool {
        guard let feed = info?["SUFeedURL"] as? String, let url = URL(string: feed),
              url.scheme?.lowercased() == "https", url.host?.isEmpty == false,
              let key = info?["SUPublicEDKey"] as? String, Data(base64Encoded: key)?.count == 32
        else { return false }
        return true
    }

    func start() {
        guard controller == nil, Self.isConfigured(Bundle.main.infoDictionary) else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: self)
    }

    // When the app is in the background, show a reminder in Settings rather
    // than taking focus or adding a permanent icon. The action resumes Sparkle.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        immediateFocus && NSApp.isActive
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate { onReminder?("Version \(update.displayVersionString) is available.") }
    }

    func standardUserDriverWillFinishUpdateSession() { onReminder?("") }
}
