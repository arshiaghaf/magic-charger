# Support

The official Mac download and Homebrew command are in the [installation instructions](README.md#install). If macOS rejects the download, do not bypass Gatekeeper. Download the current release again and report the macOS version and exact warning if it persists.

Reopen Magic Charger from Finder or Spotlight to access settings or Quit when no menu item is visible. Closing the window keeps monitoring running. **Launch at Login** is off by default. You can enable it in General. If macOS requires approval, the app shows a pending state and offers **Open Login Items…**; approve it in System Settings > General > Login Items, or use **Cancel Login Request** to remove the pending request. An enabled entry starts background monitoring when you sign in.

Open **Settings → Help** for guidance without a setup wizard. Menu-bar items appear only while supported accessories have verified charging evidence; monitoring continues when every item is hidden. Alerts are optional, and Magic Charger does not stop charging automatically.

For missing alerts, check Notifications > Magic Charger in System Settings, the app's four alert switches, Focus, and the system's screen-sharing/mirroring notification policy. A Notification Center entry does not prove a banner appeared. Hover over the notification status in Settings for details about Notification Center and sound, or open Technical Details. Focus and screen-sharing policy can still suppress presentation. Send Test is an explicit one-shot submission check; it does not simulate a charging transition. Settings changes remain your choice.

If you used a pre-release build with bundle ID `local.magiccharger.app`, the new `co.arshia.magiccharger` build starts with fresh notification permission, preferences and local session identity. Enable notifications again if wanted, review your alert/menu choices, and disable Launch at Login in the older preview before quitting it and opening the new build. If the old preview is unavailable, remove its entry in System Settings > General > Login Items. Quitting alone does not cancel its login registration. No previous settings or session history are imported or deleted.

Each accessory gets a generic local label, such as Magic Mouse 1. The bell on a device row silences only that accessory; monitoring, menu-bar items and the independent global alert choices continue. Choices for accessories with a stable local identity survive reconnects and restarts. When an accessory can only be recognized during the current connection, its label and mute choice may reset after reconnecting or quitting. A reminder appears when you mute it. Personalized system names and raw identifiers are not shown.

If accessory information cannot be read, controls show the retry message rather than claiming no accessories were detected. Monitoring retries automatically; a successful later result clears the message.

Unknown charging state can mean unsupported telemetry, conflicting observations or stale data. It does not mean 0% battery or necessarily a permission problem. See README for current profiles and validation limits.

Report reproducible bugs through GitHub issues. Include build version, generic device family, macOS version, expected/actual behavior and whether the observation was simulated or physical. Redact identifiers and personal data. Use SECURITY.md for suspected vulnerabilities.
