import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var updateSettingsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: endpoint.title, deviceName: device.name,
                                  symbol: "slider.horizontal.3", identifier: "endpoint.updateSettings.title")

                if !store.isDemo && !canWrite {
                    readEndpointPanel {
                        MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id))
                    }
                }

                updateSettingsEditor

                readEndpointPanel {
                    settingsFieldReference
                }
                .disabled(requestInProgress)

                readEndpointDetails(responseIdentifier: "endpoint.updateSettings.rawResponse", showsRawResponse: model.error == nil)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
        .onChange(of: jsonText) { model.error = nil }
        .onChange(of: extraQuery) { model.error = nil }
    }

    private var updateSettingsEditor: some View {
        readEndpointPanel {
            Text("\(endpoint.method) \(endpoint.path)")
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.accent)
                .textSelection(.enabled)
                .accessibilityIdentifier("endpoint.updateSettings.request")
            Text("Target · \(device.address)")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("endpoint.updateSettings.target")

            Divider().overlay(FleetTheme.separator)

            Text("Settings JSON")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            styledRequestJSONEditor(height: FleetLayout.isMac ? 184 : 154)
                .disabled(requestInProgress)

            if let error = model.error {
                Text(error)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("endpoint.updateSettings.error")
            }

            MinerToolCommand {
                Text(store.isDemo ? "Settings updates are locked in demo mode." :
                     "Include only the settings you want to change, using your firmware’s field names and types.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Button(action: prepare) {
                    FleetPendingButtonLabel(title: "Review settings update", pendingTitle: "Sending…", isPending: requestInProgress)
                }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac))
                .disabled(requestInProgress || !canWrite)
                .accessibilityIdentifier("endpoint.send")
            }
        }
    }
}
