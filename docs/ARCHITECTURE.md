# Architecture

- [AppDelegate](../Sources/MagicCharger/AppDelegate.swift) owns monitoring and AppKit presentation. Controls and per-device status items are separate from the lifetime of the process.
- [AccessoryMonitor](../Sources/MagicCharger/AccessoryMonitor.swift) uses public IOKit APIs. One registry snapshot per service avoids combining transition values from separate reads. It does not establish driver freshness or atomicity across devices.
- [ChargingDecoder](../Sources/MagicCharger/ChargingDecoder.swift), [AlertLifecycle](../Sources/MagicCharger/AlertLifecycle.swift) and [SessionStore](../Sources/MagicCharger/SessionStore.swift) are the source of truth for evidence, notifications and persistence. Deliberately ambiguous readings are not proof of charging. See [privacy](PRIVACY.md) for the identity boundary.
- Submitting a UserNotifications request is not proof of a visible banner. See [validation](VALIDATION.md) for the difference between synthetic and observed behavior.
