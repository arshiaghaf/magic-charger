import Foundation

/// One decoded registry observation is the source for both charging decisions.
struct ChargingDecoder {
    let vendor: Int
    let product: Int
    let transport: String?
    // Preserve OS context without gating recognized evidence to a particular version.
    let os: OperatingSystemVersion
    let percent: Int?
    let flags: Int?
    let batteryCharging: Bool?
    let isCharging: Bool?

    // The 3/4 transitions were observed on macOS 27.2 for these two models.
    // Match the known device, transport and flag values without assuming that
    // every nonzero flag, other model, or other transport has the same meaning.
    private var supportsRecognizedFlags: Bool {
        vendor == 76 && (product == 803 || product == 801) && transport == "Bluetooth"
    }

    var fullChargeEvidence: Bool {
        supportsRecognizedFlags &&
        percent == 100 && flags == 3 &&
        batteryCharging != false && isCharging != false
    }
    var state: Charging {
        if let a = batteryCharging, let b = isCharging, a != b { return .unknown }
        let explicit = (batteryCharging ?? isCharging).map { $0 ? Charging.charging : .idle }
        var indication: Charging = .unknown
        if supportsRecognizedFlags {
            switch flags {
            case 4: indication = .idle
            case 3:
                // Full does not prove the battery is still accepting current.
                if let percent = percent, (0..<100).contains(percent) { indication = .charging }
            default: break
            }
        }
        if let explicit = explicit {
            if indication != .unknown && indication != explicit { return .unknown }
            return explicit
        }
        return indication
    }
}

func reconciled(_ readings: [Reading]) -> [Reading] {
    // Snapshots normally arrive in ID order. Strict ordering also proves uniqueness.
    if zip(readings, readings.dropFirst()).allSatisfy({ $0.id < $1.id }) { return readings }
    return Dictionary(grouping: readings, by: { $0.id }).values.compactMap { group in
        guard let newest = group.max(by: { $0.sampled < $1.sampled }) else { return nil }
        guard group.count > 1 else { return newest }
        let disagreement = Set(group.map { $0.state }).count > 1 || Set(group.map { $0.percent }).count > 1 || Set(group.map { $0.fullChargeEvidence }).count > 1
        guard disagreement else { return newest }
        return Reading(id: newest.id, name: newest.name, symbol: newest.symbol, percent: nil, state: .unknown,
                       sampled: newest.sampled, evidence: "Conflicting observations for the same private device identity.")
    }.sorted { $0.id < $1.id }
}
