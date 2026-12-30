import HashFleetCore
import ReportCore
import SwiftUI

// Host the native app's staged MinerDiagnosticsView+Sections without copying its rows.
struct MinerDiagnosticsView {
    let model: MinerDiagnosticsModel
    let reduceMotion = true // Snapshot-only page. No animated updates.

    func diagURLRow(_ title: String, value: String, id: String) -> Element {
        // Never render an arbitrary URL from telemetry.
        let safe = LabPool(rawValue: value)?.rawValue ?? (value == "Not reported" ? value : "Hidden")
        return diagRow(title, value: safe, id: id)
    }

    func sectionHeader(_ title: String, symbol: String) -> Element {
        let icons = ["bolt.fill": "⚡", "thermometer.medium": "♨", "waveform.path": "∿",
                     "network": "◎", "cpu": "▣"]
        return Text([icons[symbol], title].compactMap { $0 }.joined(separator: "  "))
            .fleetFont(.subheadline, weight: .semibold).foregroundStyle(.warning)
            .accessibilityAddTraits(.isHeader)
    }

    func diagRow(_ label: String, value: String, id: String) -> Element {
        FleetReadingRow(label, value: value).accessibilityIdentifier(id)
    }
}

extension HashFleetCore.FleetFormat {
    static func difficulty(_ value: Double?) -> String {
        MiningDifficultyFormat.short(value) ?? "Not reported"
    }
}
