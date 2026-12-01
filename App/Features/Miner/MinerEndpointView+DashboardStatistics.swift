import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var dashboardStatisticsPage: some View {
        let adapter = MinerFirmwareAdapter(device: device)
        let dashboardPath = adapter.statisticsReadPath(for: .dashboardStatistics)
        let historyPath = adapter.statisticsReadPath(for: .statistics)
        let hasAlternateRoute = historyPath != nil && historyPath != dashboardPath
        let isRouteUnavailable = model.httpFailureStatus == 404 || model.httpFailureStatus == 405
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Dashboard statistics", deviceName: device.name,
                                  symbol: "chart.bar.xaxis", identifier: "endpoint.dashboardStats.title")

                if let dashboardPath {
                    if let error = model.error {
                        if isRouteUnavailable && hasAlternateRoute {
                            dashboardStatisticsCompatibility(reason: error)
                        } else {
                            readEndpointFailure(
                                title: "Dashboard statistics read failed",
                                guidance: "Check the miner connection and request options, then try again.",
                                reason: error, retryTitle: "Retry read", pendingTitle: "Reading…",
                                identifier: "endpoint.dashboardStats.failure"
                            ) {
                                dashboardStatisticsRequestContext(path: dashboardPath)
                            }
                        }
                    }

                    let allowsAlternateAfterFailure = isRouteUnavailable && hasAlternateRoute
                    if model.error == nil || allowsAlternateAfterFailure {
                        dashboardStatisticsRequest(path: dashboardPath, allowsAlternateAfterFailure: allowsAlternateAfterFailure)
                    }

                    if model.error == nil, let byteCount = model.responseByteCount {
                        dashboardStatisticsResponse(byteCount: byteCount)
                    }

                    if hasAlternateRoute && !(isRouteUnavailable && model.error != nil) {
                        dashboardStatisticsCompatibility(reason: nil)
                    }
                    readEndpointRequestOptions
                } else {
                    readEndpointPanel {
                        readEndpointStatus(
                            title: "Dashboard statistics unavailable",
                            message: "This miner’s driver provides its readings on Miner Detail.",
                            symbol: "cpu", identifier: "endpoint.dashboardStats.driverUnavailable"
                        )
                    }
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private func dashboardStatisticsRequestContext(path: String) -> some View {
        readEndpointRequestContext("GET \(path)",
                                   target: store.isDemo ? "Statistics reads are unavailable in demo mode." : "Target · \(device.address)",
                                   identifier: "endpoint.dashboardStats")
    }

    private func dashboardStatisticsRequest(path: String, allowsAlternateAfterFailure: Bool) -> some View {
        readEndpointPanel {
            MinerToolCommand {
                dashboardStatisticsRequestContext(path: path)

                if allowsAlternateAfterFailure {
                    readEndpointButton(title: "Retry read", reloadTitle: "Retry read", pendingTitle: "Reading…", tone: .secondary)
                } else if model.error == nil {
                    readEndpointButton(title: "Read dashboard statistics", reloadTitle: "Read again", pendingTitle: "Reading…")
                }
            }
        }
    }

    private func dashboardStatisticsCompatibility(reason: String?) -> some View {
        readEndpointPanel {
            MinerToolCommand {
                VStack(alignment: .leading, spacing: 5) {
                    Label(reason == nil ? "Legacy firmware" : "Dashboard route unavailable",
                          systemImage: reason == nil ? "clock.arrow.circlepath" : "exclamationmark.triangle")
                        .fleetFont(.headline)
                        .foregroundStyle(reason == nil ? FleetTheme.ink : FleetTheme.warning)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(reason == nil ? "Legacy firmware" : "Dashboard route unavailable")
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("endpoint.dashboardStats.compatibility")
                    Text(reason == nil
                         ? "Some firmware versions provide this route. Statistics history uses the standard statistics endpoint."
                         : "Open Statistics history to try the standard statistics endpoint.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                NavigationLink {
                    MinerEndpointView(device: device, store: store, endpoint: .statistics, insights: insights)
                } label: {
                    Label("Open Statistics history", systemImage: "arrow.right")
                }
                .buttonStyle(FleetPrimaryButtonStyle(tone: reason == nil ? .secondary : .accent,
                                                   size: .compact, fullWidth: !FleetLayout.isMac))
                .disabled(requestInProgress)
                .accessibilityIdentifier("endpoint.dashboardStats.openHistory")
            }

            if let reason {
                Text(reason)
                    .fleetFont(.caption, design: .monospaced)
                    .foregroundStyle(FleetTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("endpoint.dashboardStats.status")
            }
        }
    }

    private func dashboardStatisticsResponse(byteCount: Int) -> some View {
        return readEndpointPanel {
            HStack(spacing: 8) {
                if byteCount == 0 {
                    readEndpointStatus(title: "No content returned", symbol: "doc", identifier: "endpoint.dashboardStats.result")
                } else {
                    Label("Dashboard response received", systemImage: "checkmark.circle")
                        .fleetFont(.headline)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Dashboard response received")
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("endpoint.dashboardStats.result")
                }
                Spacer(minLength: 6)
                Text(byteCount.formatted(.byteCount(style: .file)))
                    .fleetFont(.caption, design: .monospaced)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("endpoint.dashboardStats.byteCount")
            }
            readEndpointRawResponse("endpoint.dashboardStats.rawResponse", title: "View raw response")
        }
    }
}
