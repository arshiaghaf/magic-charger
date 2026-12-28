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

    // Keep Sparkle's standard background-app presentation (which avoids
    // taking focus at inopportune times). Don't hide its update alert when no
    // accessory is charging and the Settings window is closed.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !state.userInitiated { onReminder?("Version \(update.displayVersionString) is available.") }
    }

    func standardUserDriverWillFinishUpdateSession() { onReminder?("") }
}
