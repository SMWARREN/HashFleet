import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var restartPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Restart device", deviceName: device.name,
                                  symbol: "arrow.clockwise", identifier: "endpoint.restart.title")
                if !store.isDemo && !canWrite {
                    MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
                }
                RestartRequestPanels(target: restartTargetPanel) {
                    if simpleCommandEffect == nil { restartRequestPanel }
                }
                restartReviewPanel
                restartResult
                readEndpointDetails(responseIdentifier: "endpoint.restart.rawResponse")
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var restartTargetPanel: some View {
        let info = store.snapshot(for: device.id)?.info
        return restartPanel {
            Label("Target miner", systemImage: "cpu")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            Divider().overlay(FleetTheme.separator)
            restartTargetField("Address", value: device.address, identifier: "address")
            restartTargetField("Hostname", value: MinerCapabilityPresentation.hostname(info: info)
                               ?? MinerCapabilityPresentation.text(info?["mdnsHostname"]), identifier: "hostname")
            restartTargetField("Firmware", value: MinerCapabilityPresentation.firmwareVersion(info: info), identifier: "firmware")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("endpoint.restart.targetPanel")
    }

    private var restartRequestPanel: some View {
        restartPanel {
            Label("Restart request", systemImage: "terminal")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            Divider().overlay(FleetTheme.separator)
            Text("\(endpoint.method) \(endpoint.path)")
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.accent)
                .textSelection(.enabled)
                .accessibilityIdentifier("endpoint.restart.request")
            Text("No request body")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
            Text(model.capability)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("endpoint.restart.requestPanel")
    }

    private var restartReviewPanel: some View {
        restartPanel {
            MinerToolCommand {
                VStack(alignment: .leading, spacing: 5) {
                    Label("Restart impact", systemImage: "exclamationmark.triangle")
                        .fleetFont(.headline)
                        .foregroundStyle(FleetTheme.warning)
                    Text("Mining and monitoring will be interrupted while the device comes back online.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                    Text(store.isDemo ? "Restart is locked in demo mode." : "Review the target, acknowledge the change, then type APPLY.")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: prepare) {
                    FleetPendingButtonLabel(title: "Review restart…", pendingTitle: "Sending restart…", isPending: requestInProgress)
                }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac))
                .disabled(!canWrite || requestInProgress)
                .accessibilityIdentifier("endpoint.send")
            }
        }
    }

    @ViewBuilder private var restartResult: some View {
        if let error = model.error {
            restartPanel {
                Label("Restart unconfirmed", systemImage: "exclamationmark.triangle")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.warning)
                Text(error)
                    .fleetFont(.subheadline)
                    .textSelection(.enabled)
                Text("If the request timed out, check the miner’s status before retrying.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
        } else if !model.response.isEmpty {
            restartPanel {
                Label("Restart request accepted", systemImage: "checkmark.circle")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.positive)
                    .accessibilityIdentifier("endpoint.restart.accepted")
                Text("The miner acknowledged the command. Check its status as it reconnects.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
        }
    }

    private func restartPanel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(FleetTheme.ink)
            .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
    }

    private func restartTargetField(_ label: String, value: String?, identifier: String) -> some View {
        LabeledContent {
            Text(value ?? MinerCapabilityPresentation.notReported)
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        } label: {
            Text(label).foregroundStyle(FleetTheme.secondary)
        }
        .fleetFont(.caption)
        .accessibilityIdentifier("endpoint.restart.target.\(identifier)")
    }
}

private struct RestartRequestPanels<Target: View, Request: View>: View {
    let target: Target
    @ViewBuilder let request: Request
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                             minimumColumnWidth: 275, spacing: 12) {
            target
            request
        }
    }
}
