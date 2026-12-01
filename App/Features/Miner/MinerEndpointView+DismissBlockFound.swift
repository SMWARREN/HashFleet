import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var dismissBlockFoundPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: endpoint.title, deviceName: device.name,
                                  symbol: "bell.slash", identifier: "endpoint.dismissBlockFound.title")

                if !store.isDemo && !canWrite {
                    readEndpointPanel {
                        MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id))
                    }
                }

                FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                     minimumColumnWidth: 234, spacing: 12) {
                    commandTargetPanel(identifier: "endpoint.dismissBlockFound")
                    dismissBlockFoundAction
                }

                if let error = model.error {
                    readEndpointPanel {
                        Label("Alert dismissal unconfirmed", systemImage: "exclamationmark.triangle")
                            .fleetFont(.headline)
                            .foregroundStyle(FleetTheme.warning)
                        Text(error)
                            .fleetFont(.subheadline)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("endpoint.dismissBlockFound.error")
                    }
                }

                readEndpointDetails(responseIdentifier: "endpoint.dismissBlockFound.rawResponse", showsRawResponse: model.error == nil)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var dismissBlockFoundAction: some View {
        MinerControlsCard(fillsHeight: true) {
            Label {
                Text("Clear the miner’s alert")
            } icon: {
                Image(systemName: "bell.slash")
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityHidden(true)
            }
            .fleetFont(.headline)
            .accessibilityAddTraits(.isHeader)

            if canWrite, let info = store.snapshot(for: device.id)?.info {
                if let active = info.raw["showNewBlock"]?.boolValue {
                    LabeledContent {
                        Text(active ? "Active" : "Inactive")
                            .foregroundStyle(active ? FleetTheme.accent : FleetTheme.secondary)
                            .accessibilityIdentifier("endpoint.dismissBlockFound.status")
                    } label: {
                        Text("Reported alert").foregroundStyle(FleetTheme.secondary)
                    }
                    .fleetFont(.caption, weight: .medium)
                }
                if let count = info.raw["blockFound"]?.intValue, count >= 0 {
                    LabeledContent {
                        Text(count.formatted())
                            .monospacedDigit()
                            .accessibilityIdentifier("endpoint.dismissBlockFound.count")
                    } label: {
                        Text("Recorded blocks").foregroundStyle(FleetTheme.secondary)
                    }
                    .fleetFont(.caption, weight: .medium)
                }
            }

            Text(store.isDemo ? "Alert dismissal is locked in demo mode." : "The miner keeps its recorded block count.")
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Button(action: prepare) {
                FleetPendingButtonLabel(title: "Review dismissal", pendingTitle: "Sending…", isPending: requestInProgress)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(!canWrite || requestInProgress)
            .accessibilityIdentifier("endpoint.send")
        }
        .foregroundStyle(FleetTheme.ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("endpoint.dismissBlockFound.action")
    }
}
