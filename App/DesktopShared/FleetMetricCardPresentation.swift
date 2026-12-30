import Foundation
import HashFleetCore

/// Presentation for the actual Overview metric cards. Keep reporting coverage, units, and
/// screen-reader values the same in both desktop hosts.
struct FleetMetricCardPresentation: Equatable, Sendable {
    let title: String
    let value: String
    let unit: String
    let symbol: String
    let caption: String
    let identifier: String
    let accessibleValue: String

    static func power(_ reading: FleetMetricTotal) -> Self {
        let value = reading.hasReading ? FleetFormat.number(reading.value) : nil
        return Self(
            title: "Total power",
            value: value ?? "—",
            unit: reading.hasReading ? "W" : "",
            symbol: "bolt.fill",
            caption: FleetReadingCaption.power(reading),
            identifier: "dashboard.totalPower",
            accessibleValue: value.map { "\($0) watts" } ?? "Not reported"
        )
    }

    static func efficiency(_ reading: FleetEfficiencyTotal) -> Self {
        let value = reading.value.map { FleetFormat.number($0, decimals: 1) }
        return Self(
            title: "Efficiency",
            value: value ?? "—",
            unit: reading.hasReading ? "J/TH" : "",
            symbol: "leaf.fill",
            caption: FleetReadingCaption.efficiency(reading),
            identifier: "dashboard.efficiency",
            accessibleValue: value.map { "\($0) joules per terahash" } ?? "Not reported"
        )
    }
}

/// Plain-language captions for aggregate readings.
///
/// The rule everywhere: a metric no online miner reported is "Not reported", never a zero, and a
/// metric only some reported is an explicitly labelled subtotal, never a whole-fleet figure.
enum FleetReadingCaption {
    /// Non-nil only when the hero number needs qualifying. A complete reading needs no note.
    static func hashrate(_ reading: FleetMetricTotal) -> String? {
        guard reading.online > 0 else { return nil }
        if !reading.hasReading {
            return "No online miner reported a hashrate. This is not a zero-hashrate fleet."
        }
        guard reading.isPartial else { return nil }
        return
            "Subtotal from \(reading.reporting) of \(reading.online) online miners. " +
                "\(reading.missing) did not report a hashrate."
    }

    static func power(_ reading: FleetMetricTotal) -> String {
        guard reading.online > 0 else { return "No miners online" }
        if !reading.hasReading {
            return "Not reported by any of the \(reading.online) online \(minerWord(reading.online))"
        }
        if reading.isPartial {
            return "Subtotal from \(reading.reporting) of \(reading.online) online miners"
        }
        return "Reported by all \(reading.online) online \(minerWord(reading.online))"
    }

    static func efficiency(_ reading: FleetEfficiencyTotal) -> String {
        guard reading.online > 0 else { return "No miners online" }
        if reading.isPartial {
            return
                "Not reported: only \(reading.reporting) of \(reading.online) online miners " +
                "reported both hashrate and power"
        }
        guard reading.hasReading else {
            return "Needs every online miner to report both hashrate and power"
        }
        return "Power per terahash across all \(reading.online) online \(minerWord(reading.online))"
    }

    private static func minerWord(_ count: Int) -> String { count == 1 ? "miner" : "miners" }
}
