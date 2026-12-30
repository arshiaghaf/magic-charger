import Foundation

struct MenuBarContent {
    let title: String
    let status: String
    let accessibilityLabel: String

    init?(_ reading: Reading, preferences: MenuBarPreferences) {
        guard reading.active else { return nil }
        // Full takes precedence only for an already eligible charging reading.
        // A reported 100% never makes an idle, unknown or stale reading visible.
        let full = reading.percent == 100
        status = full ? "Fully charged" : "Charging"
        title = Self.title(level: reading.percent.map { "\($0)%" } ?? "?", full: full, preferences: preferences)
        accessibilityLabel = "\(reading.name), \(status.lowercased()), \(reading.percent.map { "\($0) percent" } ?? "battery level unknown")"
    }

    static func title(level: String, full: Bool, preferences: MenuBarPreferences) -> String {
        var parts: [String] = []
        if preferences.percentage { parts.append(level) }
        if preferences.statusEmoji { parts.append(full ? "🔋" : "⚡️") }
        return parts.joined(separator: " ")
    }
}
