import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var bufferedLogsPage: some View {
        let hasResponse = model.error == nil && !model.response.isEmpty
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Buffered logs", deviceName: device.name,
                                  symbol: "doc.text", identifier: "endpoint.logs.title")

                if let error = model.error {
                    readEndpointFailure(title: "Log read failed",
                                        guidance: "Check the miner’s connection, then retry the read.",
                                        reason: error, retryTitle: "Retry read", pendingTitle: "Reading…",
                                        identifier: "endpoint.logs.failure") {
                        bufferedLogsRequestContext
                    }
                } else {
                    bufferedLogsRequest
                }

                if hasResponse && model.isEmptyLogBuffer {
                    emptyBufferedLogsResult
                }

                readEndpointRequestOptions

                if hasResponse && !model.isEmptyLogBuffer {
                    bufferedLogsResult
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var bufferedLogsRequest: some View {
        readEndpointPanel {
            MinerToolCommand {
                bufferedLogsRequestContext
                readEndpointButton(title: "Read logs", reloadTitle: "Read again", pendingTitle: "Reading…")
            }
        }
    }

    private var bufferedLogsRequestContext: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("\(endpoint.method) \(endpoint.path)")
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.accent)
                .textSelection(.enabled)
                .accessibilityIdentifier("endpoint.logs.request")
            Text(store.isDemo ? "Log reads are unavailable in demo mode." : "Target · \(device.address)")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("endpoint.logs.target")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyBufferedLogsResult: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerToolCommand {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "tray")
                        .fleetFont(.title3, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 44, height: 44)
                        .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Log buffer is empty")
                            .fleetFont(.title3, weight: .semibold)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("endpoint.logs.result")
                        Text("Read again after the miner records more activity.")
                            .fleetFont(.subheadline)
                            .foregroundStyle(FleetTheme.secondary)
                            .accessibilityIdentifier("endpoint.logs.emptyGuidance")
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                responseExportButton
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: !FleetLayout.isMac))
                    .accessibilityIdentifier("endpoint.logs.prepareExport")
            }
            Divider().accessibilityHidden(true)
            responseExportDetails
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 16, fill: FleetTheme.surface, border: FleetTheme.accent.opacity(0.24), cornerRadius: 18)
    }

    private var bufferedLogsResult: some View {
        readEndpointPanel {
            MinerToolCommand {
                Text("Downloaded logs")
                    .fleetFont(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("endpoint.logs.result")
                    .frame(maxWidth: .infinity, alignment: .leading)

                responseExportButton
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityIdentifier("endpoint.logs.prepareExport")
            }

            responseExportDetails

            Text(model.response)
                .fleetFont(.footnote, design: .monospaced)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 12))
                .accessibilityIdentifier("endpoint.logs.preview")
        }
    }
}
