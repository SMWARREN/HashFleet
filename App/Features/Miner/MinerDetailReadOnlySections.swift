#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
import HashFleetCore

struct MinerDetailIdentityReadings: View {
    let device: MinerDevice
    let info: MinerInfo
    @State private var revealsAddress = false

    private var activePool: MinerActivePool { MinerActivePool(info: info) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Identity & firmware").font(.headline)
            row(activePool.title, MinerDiagnosticsModel.desktopPoolHost(activePool.value), id: "detail.identity.activePool")
            row("Best difficulty", MiningDifficultyFormat.short(info.raw["bestDiff"]) ?? MinerCapabilityPresentation.notReported,
                id: "detail.identity.bestDifficulty")
            row("Firmware", MinerCapabilityPresentation.firmwareVersion(info: info) ?? MinerCapabilityPresentation.notReported,
                id: "detail.identity.firmware")
            row("Core voltage", FleetFormat.measurement(FleetFormat.sensor(info, keys: "coreVoltage"), unit: "mV"),
                id: "detail.identity.coreVoltage")
            row("Wi-Fi signal", FleetFormat.measurement(
                FleetFormat.sensor(info, keys: "wifiRSSI", "wifiRssi", allowNegative: true), unit: "dBm"
            ), id: "detail.identity.wifiSignal")
            HStack {
                Text("Address")
                Spacer()
                Text(revealsAddress ? device.address : "Hidden")
                    .desktopTextAccessibility(id: revealsAddress ? "detail.privateAddress.value" : "detail.privateAddress.masked")
                let action = revealsAddress ? "Hide" : "Reveal"
                Button(action) { revealsAddress.toggle() }
                    .desktopSidebarControl(action, id: "detail.privateAddress.reveal", help: "Show or hide this miner's address")
            }
        }
        .fleetOverviewID("detail.identityDisclosure")
    }

    private func row(_ title: String, _ value: String, id: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
            Spacer(minLength: 12)
            Text(value)
                .desktopTextAccessibility(id: id, spokenText: "\(title), \(value)")
                .multilineTextAlignment(.trailing)
        }
    }
}

#endif
