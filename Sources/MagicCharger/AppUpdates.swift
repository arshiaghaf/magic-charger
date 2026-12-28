import AppKit
import Sparkle

/// A presentation of Sparkle's active update session, not a separate version check.
struct AppUpdateAvailability: Equatable {
    enum Action: Equatable {
        case download, install, details
        var title: String {
            switch self {
            case .download: "Download Update…"
            case .install: "Install Update…"
            case .details: "View Update…"
            }
        }
    }
    let version: String
    let action: Action

    init(version: String, stage: SPUUserUpdateStage, informationOnly: Bool) {
        self.version = version
        if informationOnly { action = .details; return }
        switch stage {
        case .notDownloaded: action = .download
        case .downloaded: action = .install
        case .installing: action = .details
        @unknown default: action = .details
        }
    }
}

/// Owns one updater for the lifetime of the menu-bar app. Unconfigured source
/// builds can browse releases but never schedule checks or install updates.
final class AppUpdates: NSObject, SPUStandardUserDriverDelegate, SPUUpdaterDelegate {
    private(set) var controller: SPUStandardUpdaterController?
    private(set) var availability: AppUpdateAvailability? {
        didSet { if availability != oldValue { onAvailability?(availability) } }
    }
    var onAvailability: ((AppUpdateAvailability?) -> Void)? {
        didSet { onAvailability?(availability) }
    }

    static func isConfigured(_ info: [String: Any]?) -> Bool {
        guard info?["SURequireSignedFeed"] as? Bool == true,
              let feed = info?["SUFeedURL"] as? String, let url = URL(string: feed),
              url.scheme?.lowercased() == "https", url.host?.isEmpty == false,
              let key = info?["SUPublicEDKey"] as? String, Data(base64Encoded: key)?.count == 32
        else { return false }
        return true
    }

    func start() {
        guard controller == nil, Self.isConfigured(Bundle.main.infoDictionary) else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
    }

    // Keep Sparkle's standard background-app presentation (which avoids
    // taking focus at inopportune times). Don't hide its update alert when no
    // accessory is charging and the Settings window is closed.
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        offer(AppUpdateAvailability(version: update.displayVersionString, stage: state.stage,
                                    informationOnly: update.isInformationOnlyUpdate))
    }

    func offer(_ candidate: AppUpdateAvailability) { availability = candidate }

    // The offered action is no longer available once the user installs, skips, or defers.
    func updater(_ updater: SPUUpdater, userDidMake choice: SPUUserUpdateChoice,
                 forUpdate updateItem: SUAppcastItem, state: SPUUserUpdateState) {
        availability = nil
    }

    func standardUserDriverWillFinishUpdateSession() { availability = nil }
}
