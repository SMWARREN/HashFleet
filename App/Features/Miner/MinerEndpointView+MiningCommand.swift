import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var miningCommandPage: some View {
        let isResume = endpoint == .resume
        let identifier = isResume ? "endpoint.resume" : "endpoint.pause"
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: endpoint.title, deviceName: device.name,
                                  symbol: isResume ? "play.circle" : "pause.circle", identifier: "\(identifier).title")

                if !store.isDemo && !canWrite {
                    readEndpointPanel {
                        MinerOfflineSettingsNotice(snapshot: store.snapshot(for: device.id))
                    }
                }

                FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                     minimumColumnWidth: 234, spacing: 12) {
                    commandTargetPanel(identifier: identifier)
                    miningCommandAction(isResume: isResume, identifier: identifier)
                }

                if let error = model.error {
                    readEndpointPanel {
                        Label(isResume ? "Resume request unconfirmed" : "Pause request unconfirmed",
                              systemImage: "exclamationmark.triangle")
                            .fleetFont(.headline)
                            .foregroundStyle(FleetTheme.warning)
                        Text(error)
                            .fleetFont(.subheadline)
                            .textSelection(.enabled)
                            .accessibilityIdentifier("\(identifier).error")
                    }
                }

                readEndpointDetails(responseIdentifier: "\(identifier).rawResponse", showsRawResponse: model.error == nil)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private func miningCommandAction(isResume: Bool, identifier: String) -> some View {
        MinerControlsCard(fillsHeight: true) {
            Label {
                Text(isResume ? "Start hashing again" : "Hashing will stop")
            } icon: {
                Image(systemName: isResume ? "play.circle.fill" : "pause.circle.fill")
                    .foregroundStyle(isResume ? FleetTheme.positive : FleetTheme.warning)
                    .accessibilityHidden(true)
            }
            .fleetFont(.headline)
            .accessibilityAddTraits(.isHeader)

            if isResume, canWrite, store.snapshot(for: device.id)?.info?.miningPaused == true {
                Text("Miner reports mining paused")
                    .fleetFont(.caption, weight: .medium)
                    .foregroundStyle(FleetTheme.warning)
                    .accessibilityIdentifier("\(identifier).paused")
            }

            Text(isResume ? "Check this miner’s hashrate after it accepts the request." :
                 "Use Resume Mining to start hashing on this miner again.")
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if store.isDemo {
                Text(isResume ? "Resume requests are locked in demo mode." : "Pause requests are locked in demo mode.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }

            Button(action: prepare) {
                FleetPendingButtonLabel(title: isResume ? "Review resume request" : "Review pause request",
                                        pendingTitle: "Sending…", isPending: requestInProgress)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(!canWrite || requestInProgress)
            .accessibilityIdentifier("endpoint.send")
        }
        .foregroundStyle(FleetTheme.ink)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(identifier).action")
    }
}
