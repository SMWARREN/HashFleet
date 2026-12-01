#if os(iOS)
import SwiftUI
import HashFleetWatchCore

struct FleetWatchSettingsPage: View {
    let store: FleetStore
    @Environment(\.dynamicTypeSize) private var typeSize
    private var setup: FleetWatchSetupCoordinator { FleetWatchSetupCoordinator.shared }

    var body: some View {
        FleetSettingsForm {
            introduction
            importSection
            watchConnectionSection
        }
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .navigationTitle("Apple Watch")
        .navigationBarTitleDisplayMode(.inline)
        .task { setup.start() }
        .accessibilityIdentifier("monitoring.watch.page")
    }

    private var introduction: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            HStack(spacing: 15) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Your miners, even when your phone is off.")
                        .fleetFont(.title2, weight: .bold)
                        .foregroundStyle(FleetTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("monitoring.watch.hero")
                    Text("Hash Fleet keeps a separate miner list on your Watch and can read supported miners directly over Wi-Fi.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize {
                    Image(systemName: "applewatch")
                        .font(.system(size: 39, weight: .medium))
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 62, height: 74)
                        .background(FleetWelcomeLighting.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
                        .accessibilityHidden(true)
                }
            }
            .padding(18)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        }
    }

    private var importSection: some View {
        let selection = FleetWatchSetupSelection(devices: store.devices, isDemo: store.isDemo)
        return FleetSettingsSection("Optional import from iPhone") {
            if store.isDemo {
                watchNote(
                    symbol: "flask", title: "Demo fleet",
                    message: "Exit demo to import saved miners. You can also try sample data on your Watch.",
                    tint: FleetTheme.accent
                )
            } else {
                ForEach(selection.miners) { miner in
                    importMinerRow(miner)
                }
                importControls(selection)
            }
        }
    }

    private func importMinerRow(_ miner: WatchMiner) -> some View {
        HStack(spacing: 12) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: "server.rack")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 40, height: 40)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(miner.name)
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.ink)
                Text(miner.address)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .privacySensitive()
    }

    private func importControls(_ selection: FleetWatchSetupSelection) -> some View {
        let count = selection.miners.count
        let limit = WatchFleetLimits.maximumMiners
        return VStack(alignment: .leading, spacing: 12) {
            if count == 0 {
                watchNote(
                    symbol: "tray", title: "No eligible miners",
                    message: "Add a supported local miner to Fleet to make it available for import."
                )
            }
            if selection.skippedCount > 0 {
                supportingText("Import supports compatible local miners with unique addresses and without login credentials.")
            }
            if count > limit {
                supportingText("A Watch holds up to \(limit) miners. Add the miners you need directly on your Watch.")
            }
            Button {
                setup.send(selection.miners)
            } label: {
                Label(sendTitle(for: count), systemImage: "applewatch.and.arrow.forward")
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(count == 0 || count > limit)
            .accessibilityIdentifier("monitoring.watch.send")
            supportingText(setup.status)
                .accessibilityIdentifier("monitoring.watch.status")
            supportingText("On your Watch, review the transfer and tap Import. It adds missing miners to your existing Watch list.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sendTitle(for count: Int) -> String {
        switch count {
        case 0: "Send miners to Watch"
        case 1: "Send 1 miner to Watch"
        default: "Send \(count) miners to Watch"
        }
    }

    private var watchConnectionSection: some View {
        FleetSettingsSection("Using Hash Fleet on your Watch") {
            VStack(alignment: .leading, spacing: 9) {
                watchNote(
                    symbol: "applewatch", title: "Set up on your Watch",
                    message: "Open Hash Fleet on your Watch to scan for miners or enter a local address.",
                    tint: FleetTheme.accent
                )
                Divider().accessibilityHidden(true)
                watchNote(
                    symbol: "wifi", title: "Local Wi-Fi",
                    message: "Connect to Wi-Fi that can reach your miners. Cellular alone cannot reach private home-network addresses."
                )
                Divider().accessibilityHidden(true)
                watchNote(
                    symbol: "clock", title: "Last available reading",
                    message: "The Watch refreshes while Hash Fleet is active. If a miner is unreachable, its last reading keeps its original timestamp."
                )
                Divider().accessibilityHidden(true)
                watchNote(
                    symbol: "lock.shield", title: "What import shares",
                    message: "Import sends miner names and local addresses. Pool credentials, wallet addresses, Wi-Fi secrets and miner settings stay private."
                )
            }
        }
    }

    @ViewBuilder
    private func watchNote(
        symbol: String,
        title: String,
        message: String,
        tint: Color = FleetTheme.secondary
    ) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                supportingText(message)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        } else {
            MonitoringNoteRow(symbol: symbol, title: title, message: message, tint: tint)
        }
    }

    private func supportingText(_ message: String) -> some View {
        Text(message)
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
#endif
