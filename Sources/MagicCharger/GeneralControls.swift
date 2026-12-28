import AppKit
import ServiceManagement
import Sparkle

struct LoginItemViewState {
    let toggle: NSControl.StateValue
    let canToggle: Bool
    let needsApproval: Bool

    init(_ status: SMAppService.Status) {
        toggle = status == .enabled ? .on : (status == .requiresApproval ? .mixed : .off)
        canToggle = status == .notRegistered || status == .notFound || status == .enabled
        needsApproval = status == .requiresApproval
    }
}

final class GeneralControls: NSObject {
    let view: NSStackView
    private(set) lazy var availableUpdateView: NSView = buildAvailabilityStrip()
    var onLayoutChange: (() -> Void)?
    private let releaseVersion = NSTextField(labelWithString: "")
    private let releaseAction = NSButton(title: "", target: nil, action: nil)
    private var availability: AppUpdateAvailability?
    private var openActiveUpdate: (() -> Void)?
    private let loginToggle = NSButton(checkboxWithTitle: "Launch at Login", target: nil, action: nil)
    private let loginHint = NSTextField(wrappingLabelWithString: "")
    private let loginSettingsButton: NSButton
    private let cancelLoginButton = NSButton(title: "Cancel Login Request", target: nil, action: nil)
    private let updatesButton: NSButton
    private let automaticChecks = NSButton(checkboxWithTitle: "Automatically check for updates", target: nil, action: nil)
    private let updateFeedback = NSTextField(wrappingLabelWithString: "")
    private let onLoginChange: (Bool) -> Void

    init(target: AnyObject, updates: Selector, loginSettings: Selector,
         onLoginChange: @escaping (Bool) -> Void) {
        self.onLoginChange = onLoginChange
        loginSettingsButton = NSButton(title: "Open Login Items…", target: target, action: loginSettings)
        let generalTitle = DashboardStyle.title("General")
        loginToggle.setAccessibilityHelp("Start Magic Charger automatically when you sign in. Off until you enable it.")
        loginHint.font = .systemFont(ofSize: 11); loginHint.textColor = .secondaryLabelColor
        loginSettingsButton.bezelStyle = .inline; loginSettingsButton.isHidden = true
        loginSettingsButton.setAccessibilityHelp("Open macOS Login Items settings to approve Magic Charger.")
        cancelLoginButton.bezelStyle = .inline; cancelLoginButton.isHidden = true
        cancelLoginButton.setAccessibilityHelp("Remove the pending login item registration.")
        updatesButton = NSButton(title: "View Releases…", target: target, action: updates)
        updatesButton.keyEquivalent = "u"; updatesButton.keyEquivalentModifierMask = .command
        updatesButton.setAccessibilityHelp("Open the official Magic Charger releases page in your browser.")
        automaticChecks.isHidden = true
        updateFeedback.font = .systemFont(ofSize: 11); updateFeedback.textColor = .secondaryLabelColor; updateFeedback.isHidden = true
        view = NSStackView(views: [generalTitle, loginToggle, loginHint, loginSettingsButton, cancelLoginButton, automaticChecks, updatesButton, updateFeedback]); view.orientation = .vertical; view.alignment = .leading; view.spacing = 7
        super.init()
        loginHint.isHidden = true
        view.setCustomSpacing(10, after: generalTitle)
        loginToggle.target = self; loginToggle.action = #selector(changeLogin(_:))
        cancelLoginButton.target = self; cancelLoginButton.action = #selector(cancelLogin)
        loginHint.widthAnchor.constraint(equalTo: view.widthAnchor).isActive = true
        updateFeedback.widthAnchor.constraint(equalTo: view.widthAnchor).isActive = true
    }

    func updateLogin(status: SMAppService.Status, feedback: String = "") {
        let viewState = LoginItemViewState(status)
        loginToggle.allowsMixedState = viewState.needsApproval
        loginToggle.state = viewState.toggle
        loginToggle.isEnabled = viewState.canToggle
        loginSettingsButton.isHidden = !viewState.needsApproval
        cancelLoginButton.isHidden = !viewState.needsApproval
        switch status {
        case .enabled: loginHint.stringValue = ""
        case .notRegistered: loginHint.stringValue = ""
        case .requiresApproval: loginHint.stringValue = "Approve Magic Charger in Login Items."
        case .notFound: loginHint.stringValue = "Login item not found. Turn it on to retry."
        @unknown default: loginHint.stringValue = "Login item status unavailable."
        }
        if !feedback.isEmpty { loginHint.stringValue = feedback }
        loginHint.isHidden = loginHint.stringValue.isEmpty
    }

    func configureUpdates(_ controller: SPUStandardUpdaterController) {
        // Bring the *existing* standard update alert forward. This never starts a
        // second check or downloads a file around Sparkle's native confirmation.
        openActiveUpdate = { [weak controller] in controller?.userDriver.showUpdateInFocus() }
        updatesButton.title = "Check for Updates…"
        updatesButton.setAccessibilityHelp("Check for a new version of Magic Charger.")
        updatesButton.target = controller
        updatesButton.action = #selector(SPUStandardUpdaterController.checkForUpdates(_:))
        updatesButton.bind(.enabled, to: controller.updater, withKeyPath: #keyPath(SPUUpdater.canCheckForUpdates), options: nil)
        automaticChecks.bind(.value, to: controller.updater, withKeyPath: #keyPath(SPUUpdater.automaticallyChecksForUpdates), options: nil)
        automaticChecks.isHidden = false
    }

    private func buildAvailabilityStrip() -> NSView {
        let caption = DashboardStyle.title("Update available")
        releaseVersion.font = .preferredFont(forTextStyle: .subheadline)
        releaseVersion.textColor = .secondaryLabelColor
        releaseVersion.lineBreakMode = .byTruncatingMiddle
        let labels = NSStackView(views: [caption, releaseVersion])
        labels.orientation = .vertical
        labels.alignment = .leading
        labels.spacing = 2
        labels.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        releaseAction.target = self
        releaseAction.action = #selector(openUpdate)
        releaseAction.bezelStyle = .rounded
        releaseAction.bezelColor = .controlAccentColor
        releaseAction.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = NSStackView(views: [labels, NSView(), releaseAction])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 8

        let strip = DashboardStyle.group([row])
        strip.isHidden = true
        return strip
    }

    func updateAvailability(_ candidate: AppUpdateAvailability?) {
        guard candidate != availability else { return }
        availability = candidate
        releaseVersion.stringValue = candidate?.version ?? ""
        releaseAction.title = candidate?.action.title ?? ""
        releaseAction.setAccessibilityHelp(candidate.map { "Open the update window for version \($0.version)." })
        availableUpdateView.isHidden = candidate == nil
        onLayoutChange?()
    }

    @objc private func openUpdate() {
        guard availability != nil else { return }
        openActiveUpdate?()
    }

    func updateFeedbackForUpdates(_ message: String) {
        updateFeedback.stringValue = message
        updateFeedback.isHidden = message.isEmpty
    }

    @objc private func changeLogin(_ sender: NSButton) { onLoginChange(sender.state == .on) }
    @objc private func cancelLogin() { onLoginChange(false) }
}
