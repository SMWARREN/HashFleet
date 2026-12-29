import HashFleetCore

/// Fault, operational, and connection states the miner explicitly reports about itself.
///
/// Audited ESP-Miner master system_api_json.c, 2026-09-06:
/// - `miningPaused` is explicitly reported as a boolean or 0/1; never inferred from temperature or model.
/// - `power_fault` and `hardware_fault` are added only while a fault is active and carry a human-readable message.
/// - `overheat_mode` is always present as 0/1.
/// - `isUsingFallbackStratum` is 0/1.
/// Share statistics note: uses "may reset" rather than a categorical reset claim unless proven by current observation.
struct MinerReportedAlerts: Equatable, Sendable {
    static let pausedMiningMessage = "Mining is paused by the miner. Hashes and shares are currently suspended."

    let messages: [String]
    var isEmpty: Bool { messages.isEmpty }

    init?(info: MinerInfo, includesPause: Bool = true) {
        var found: [String] = []

        if includesPause, info.miningPaused {
            found.append(Self.pausedMiningMessage)
        }
        if info.raw["overheat_mode"]?.boolValue == true {
            found.append("Overheat protection is active. The miner reports it throttled or stopped itself. "
            + "Check cooling before changing settings.")
        }
        if let fault = MinerCapabilityPresentation.text(info.raw["power_fault"]) {
            found.append("Power fault reported: \(fault)")
        }
        if let fault = MinerCapabilityPresentation.text(info.raw["hardware_fault"]) {
            found.append("Hardware fault reported: \(fault)")
        }
        if info.raw["isUsingFallbackStratum"]?.boolValue == true {
            let pool = MinerCapabilityPresentation.text(info.raw["fallbackStratumURL"])
            found.append(
                "Mining on the fallback pool\(pool.map { " (\($0))" } ?? ""). "
                    + "Share statistics may reset when switching pools."
            )
        }
        guard !found.isEmpty else { return nil }
        messages = found
    }
}
