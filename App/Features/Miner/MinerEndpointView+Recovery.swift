import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var recoveryPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Recovery page", deviceName: device.name,
                                  symbol: "doc.badge.gearshape", identifier: "endpoint.recovery.title")

                if let error = model.error {
                    readEndpointFailure(title: "Recovery page read failed",
                                        guidance: "Check the miner connection and whether its firmware provides a recovery page.",
                                        reason: error, retryTitle: "Retry read", pendingTitle: "Reading…",
                                        identifier: "endpoint.recovery.failure") {
                        recoveryRequestContext
                    }
                } else {
                    recoveryRequest
                    if let byteCount = model.responseByteCount {
                        if byteCount == 0 {
                            emptyRecoveryResponse
                        } else {
                            recoveryResponse(byteCount: byteCount)
                        }
                    }
                }

                readEndpointRequestOptions
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var recoveryRequest: some View {
        readEndpointPanel {
            MinerToolCommand {
                recoveryRequestContext
                readEndpointButton(title: "Read recovery page", reloadTitle: "Read again", pendingTitle: "Reading…")
            }

            Text(store.isDemo ? "Recovery reads are unavailable in demo mode." :
                 "Inspect the miner’s recovery HTML as plain text.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var recoveryRequestContext: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("\(endpoint.method) \(endpoint.path)")
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.accent)
                .textSelection(.enabled)
                .accessibilityIdentifier("endpoint.recovery.request")
            Text("Target · \(device.address)")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("endpoint.recovery.target")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyRecoveryResponse: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerToolCommand {
                HStack(spacing: 12) {
                    Image(systemName: "doc")
                        .fleetFont(.title3, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 44, height: 44)
                        .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)
                    Text("No content returned")
                        .fleetFont(.title3, weight: .semibold)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("endpoint.recovery.result")
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                responseExportButton
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: !FleetLayout.isMac))
                    .accessibilityIdentifier("endpoint.recovery.prepareExport")
            }
            if model.exportedFile != nil || model.exportError != nil {
                Divider().accessibilityHidden(true)
                responseExportDetails
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 16, fill: FleetTheme.surface, border: FleetTheme.accent.opacity(0.24), cornerRadius: 18)
    }

    private func recoveryResponse(byteCount: Int) -> some View {
        readEndpointPanel {
            MinerToolCommand {
                VStack(alignment: .leading, spacing: 5) {
                    Label {
                        Text("Recovery response received")
                    } icon: {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(FleetTheme.positive)
                            .accessibilityHidden(true)
                    }
                    .fleetFont(.headline)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Recovery response received")
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("endpoint.recovery.result")

                    Text(byteCount.formatted(.byteCount(style: .file)))
                        .fleetFont(.caption, design: .monospaced)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("endpoint.recovery.byteCount")
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                responseExportButton
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityIdentifier("endpoint.recovery.prepareExport")
            }

            Divider().overlay(FleetTheme.separator)
            DisclosureGroup("Page source") {
                Text(model.response)
                    .fleetFont(.caption, design: .monospaced)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 12))
                    .padding(.top, 8)
                    .accessibilityIdentifier("endpoint.recovery.source")
            }
            .accessibilityIdentifier("endpoint.recovery.sourceDisclosure")

            if model.exportedFile != nil || model.exportError != nil {
                responseExportDetails
            }
        }
    }
}
