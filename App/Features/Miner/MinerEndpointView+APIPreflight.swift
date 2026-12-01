import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var apiPreflightPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "API preflight capabilities", deviceName: device.name,
                                  symbol: "checklist", identifier: "endpoint.preflight.title")

                if let error = model.error {
                    readEndpointFailure(title: "Preflight check failed",
                                        guidance: "Check the miner connection and whether its firmware supports this request.",
                                        reason: error, retryTitle: "Retry check", pendingTitle: "Checking…",
                                        identifier: "endpoint.preflight.failure") {
                        preflightRequestContext
                    }
                } else {
                    apiPreflightRequest
                    if let result = model.preflightResult {
                        apiPreflightResponse(result)
                    }
                }

                readEndpointRequestOptions
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var preflightRequestContext: some View {
        readEndpointRequestContext("\(endpoint.method) \(endpoint.path)",
                                   target: "Target · \(device.address)",
                                   identifier: "endpoint.preflight")
    }

    private var apiPreflightRequest: some View {
        readEndpointPanel {
            MinerToolCommand {
                preflightRequestContext
                readEndpointButton(title: "Check capabilities", reloadTitle: "Check again", pendingTitle: "Checking…")
            }

            Text(store.isDemo ? "Preflight checks are unavailable in demo mode." :
                 "Inspect the API methods and browser access rules reported by the miner.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func apiPreflightResponse(_ result: MinerAPIPreflightResult) -> some View {
        readEndpointPanel {
            MinerAPIPreflightSummary(result: result)

            if result.body.isEmpty {
                Text("No response body")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("endpoint.preflight.noBody")
            } else {
                Divider().overlay(FleetTheme.separator)
                readEndpointRawResponse("endpoint.preflight.responseBody", title: "Response body")
            }
        }
    }
}

private struct MinerAPIPreflightSummary: View {
    let result: MinerAPIPreflightResult
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let fields: [(id: String, title: LocalizedStringKey, value: String?)] = [
            ("methods", "HTTP methods", result.allowedMethods),
            ("browserMethods", "Cross-origin methods", result.crossOriginMethods),
            ("origin", "Allowed origin", result.allowedOrigin),
            ("headers", "Allowed request headers", result.allowedRequestHeaders)
        ]
        let reported = fields.compactMap { field in
            field.value.map { (id: field.id, title: field.title, value: $0) }
        }

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Label {
                    Text(result.statusCode == nil ? "Firmware status" : "Preflight response")
                } icon: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(FleetTheme.positive)
                        .accessibilityHidden(true)
                }
                .fleetFont(.headline)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(result.statusCode == nil ? "Firmware status" : "Preflight response")
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("endpoint.preflight.result")

                if let status = result.statusCode {
                    Spacer(minLength: 0)
                    Text("HTTP \(status.formatted(.number.grouping(.never)))")
                        .fleetFont(.caption, weight: .semibold, design: .monospaced)
                        .foregroundStyle(FleetTheme.positive)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(FleetTheme.positive.opacity(0.10), in: Capsule())
                        .fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: true)
                        .accessibilityIdentifier("endpoint.preflight.status")
                }
            }

            if result.statusCode == nil {
                Label("This firmware uses its status API for the check.", systemImage: "cpu")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("This firmware uses its status API for the check.")
                    .accessibilityIdentifier("endpoint.preflight.firmwareStatus")
            } else if reported.isEmpty {
                Label("No capability headers reported", systemImage: "list.bullet.rectangle")
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("No capability headers reported")
                    .accessibilityIdentifier("endpoint.preflight.noHeaders")
            } else {
                FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: 132, spacing: 8) {
                    ForEach(reported, id: \.id) { field in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(field.title)
                                .fleetFont(.caption, weight: .medium)
                                .foregroundStyle(FleetTheme.secondary)
                            Text(field.value)
                                .fleetFont(.footnote, weight: .semibold, design: .monospaced)
                                .textSelection(.enabled)
                                .accessibilityIdentifier("endpoint.preflight.header.\(field.id)")
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(10)
                        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }
}
