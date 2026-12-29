#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI

/// The original endpoint page presents the result, not replacement telemetry.
struct DesktopDashboardStatisticsPage: View {
    enum Result: Equatable {
        case idle, reading, received(DesktopDashboardStatisticsReceipt), unavailable, failed
    }

    let deviceName: String
    let readPath: String?
    let result: Result
    let read: (@MainActor @Sendable () -> Void)?

    private var receipt: DesktopDashboardStatisticsReceipt? {
        if case .received(let value) = result { return value }
        return nil
    }

    private var status: String {
        switch result {
        case .idle: read == nil ? "No saved dashboard statistics response" : "No response yet"
        case .reading: "Waiting for the miner"
        case .received(let value): value.byteCount == 0 ? "No content" : "Response received"
        case .unavailable: "Dashboard statistics endpoint unavailable"
        case .failed: "Dashboard statistics read failed"
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Dashboard statistics").desktopTextAccessibility(id: "endpoint.dashboardStats.title", isHeading: true)
                    .fleetFont(.title2, weight: .bold).fleetOverviewInk(FleetTheme.ink)
                Text(deviceName).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                MinerControlsCard {
                    Text(readPath.map { "GET \($0)" } ?? "No verified route for this miner")
                        .desktopTextAccessibility(id: "endpoint.dashboardStats.request")
                        .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                        .fleetOverviewInk(FleetTheme.accent)
                    Text(receipt.map { "Captured \($0.capturedAt.formatted(date: .abbreviated, time: .shortened))" }
                         ?? "Exact endpoint only. No history fallback.")
                        .desktopTextAccessibility(id: "endpoint.dashboardStats.source")
                        .fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
                    if let read, readPath != nil {
                        let label = result == .reading ? "Reading…" : "Read dashboard statistics"
                        Button(action: read, label: { Text(label) })
                            .desktopSidebarControl(label, id: "endpoint.dashboardStats.run")
                            .frame(minHeight: 44)
                            .disabled(result == .reading)
                    }
                }
                MinerControlsCard {
                    Text(status).desktopTextAccessibility(id: "endpoint.dashboardStats.result", isHeading: true)
                        .fleetFont(.headline).fleetOverviewInk(FleetTheme.ink)
                    if let receipt {
                        Text("\(receipt.byteCount.formatted()) bytes")
                            .desktopTextAccessibility(id: "endpoint.dashboardStats.byteCount")
                            .fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                    }
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
    }
}
#else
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
                                reason: error, buttonTitles: ("Retry read", "Reading…"),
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
#endif
