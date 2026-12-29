#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
import HashFleetCore

/// Adapter rendering of the original shared informational row. It contains no action.
struct MonitoringNoteRow: View {
    let symbol: String
    var title: String?
    let message: String
    var tint: Color = FleetTheme.secondary

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            FleetSidebarIconTile(style: FleetSidebarIconStyle(symbol: symbol, tint: .gray))
            VStack(alignment: .leading, spacing: 3) {
                if let title {
                    Text(title).fleetFont(.subheadline, weight: .semibold).fleetOverviewInk(tint)
                        .fleetOverviewID("monitoring.note.\(title)")
                }
                Text(message).fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Small native leaves used by the original alert screens on SwiftCrossUI.
struct FleetMinerAlertHero: View {
    let title: String
    let message: String
    let identifier: String
    let symbol: String

    var body: some View {
        HStack(alignment: .center, spacing: 15) {
            FleetSidebarIconTile(style: FleetSidebarIconStyle(symbol: symbol, tint: .amber), size: 42)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).fleetOverviewID(identifier, heading: true).fleetFont(.title2, weight: .bold)
                Text(message).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(22)
        .background { FleetWelcomeLighting(placement: .wideHero) }
    }
}

struct FleetMinerAlertRoster<Destination: View>: View {
    let devices: [MinerDevice]
    let symbol: String
    let unit: String
    let emptyMessage: String
    let identifierPrefix: String
    let policy: (UUID) -> (isEnabled: Bool, threshold: Double)
    var onOpenMiner: ((MinerDevice) -> Void)? = nil
    @ViewBuilder var destination: (MinerDevice) -> Destination

    var body: some View {
        FleetSettingsSection("Per-miner alerts") {
            if devices.isEmpty {
                Text(emptyMessage).padding(12)
            }
            ForEach(devices) { device in
                minerRow(device)
            }
        }
    }

    @ViewBuilder
    private func minerRow(_ device: MinerDevice) -> some View {
        let state = policy(device.id)
        let threshold = "Threshold \(state.threshold.formatted(.number.precision(.fractionLength(0...1)))) \(unit)"
        let status = state.isEnabled ? "On" : "Off"
        let id = "\(identifierPrefix).miner.\(device.id)"
        let label = HStack {
            FleetSidebarIconTile(style: FleetSidebarIconStyle(symbol: symbol, tint: .teal), size: 28)
            VStack(alignment: .leading) {
                Text(device.name).fleetFont(.headline)
                Text(threshold).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
            }
            Spacer()
            Text(status).fleetFont(.subheadline)
            if onOpenMiner != nil {
                DesktopMinerCardGlyph(symbol: "chevron.forward").fill(FleetTheme.secondary)
                    .frame(width: 12, height: 12).desktopDecorativeArtwork()
            }
        }
        Button { onOpenMiner?(device) } label: { label }
            .desktopSidebarControl(device.name, id: id, help: threshold, status: status)
            .disabled(onOpenMiner == nil)
    }
}

struct FleetMinerAlertStorageNotice: View {
    let message: String
    let identifierPrefix: String
    var body: some View { Text(message) }
}

struct FleetMinerAlertSaveNotice: View {
    let issue: MinerAlertSaveIssue
    let identifierPrefix: String
    var body: some View { Text(issue.message) }
}

/// Native text input is deliberately a narrow leaf. The original policy model owns validation.
struct FleetMinerAlertThresholdInput: View {
    let title: String
    let unit: String
    @Binding var text: String
    let isDisabled: Bool
    let accessibilityIdentifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
            HStack {
                TextField("Threshold (\(unit))", text: $text)
                    .disabled(isDisabled)
                    .fleetOverviewID(accessibilityIdentifier)
                Text(unit)
            }
        }
    }
}
#endif
