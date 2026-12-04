import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var identifyPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Identify device", deviceName: device.name,
                                  symbol: "dot.radiowaves.left.and.right", identifier: "endpoint.identify.title")

                if !store.isDemo && !canWrite {
                    readEndpointPanel {
                        MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id))
                    }
                }

                FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                     minimumColumnWidth: 234, spacing: 12) {
                    commandTargetPanel(identifier: "endpoint.identify")
                    identifyAction
                }

                if let error = model.error {
                    readEndpointPanel {
                        Label("Identify request unconfirmed", systemImage: "exclamationmark.triangle")
                            .fleetFont(.headline)
                            .foregroundStyle(FleetTheme.warning)
                        Text(error)
                            .fleetFont(.subheadline)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("endpoint.identify.error")
                    }
                }

                readEndpointDetails(responseIdentifier: "endpoint.identify.rawResponse", showsRawResponse: model.error == nil)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var identifyAction: some View {
        MinerControlsCard(fillsHeight: true) {
            Label("Locate this miner", systemImage: "location.viewfinder")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            Text("Ask the selected miner to signal so you can find it among your hardware.")
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(store.isDemo ? "Identify requests are locked in demo mode." : "The signal depends on the miner’s firmware.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: prepare) {
                FleetPendingButtonLabel(title: "Review identify request", pendingTitle: "Sending…", isPending: requestInProgress)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(!canWrite || requestInProgress)
            .accessibilityIdentifier("endpoint.send")
        }
        .foregroundStyle(FleetTheme.ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("endpoint.identify.action")
    }
}
