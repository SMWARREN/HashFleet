import ReportCore
import SwiftUI

// Host the native app's staged MinerDiagnosticsView+Sections without copying its rows.
struct MinerDiagnosticsView {
    let model: MinerDiagnosticsModel

    func sectionHeader(_ title: String, symbol: String) -> Element {
        let icons = ["bolt.fill": "⚡", "thermometer.medium": "♨", "waveform.path": "∿"]
        return Text([icons[symbol], title].compactMap { $0 }.joined(separator: "  "))
            .fleetFont(.subheadline, weight: .semibold).foregroundStyle(.warning)
            .accessibilityAddTraits(.isHeader)
    }

    func diagRow(_ label: String, value: String, id: String) -> Element {
        Text("\(label):   \(value)").fleetFont(.subheadline).accessibilityIdentifier(id)
    }
}
