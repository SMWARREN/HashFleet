#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

#if !HASHFLEET_DESKTOP_ADAPTER
extension MinerEndpointView {
    private var usesReadOnlyCgminer: Bool {
        let info = store.snapshot(for: device.id)?.info
        return !store.isDemo && store.minerDriverCapabilities(for: device, info: info).isReadOnly
    }

    private var hasUnrecognizedSystemInfoReply: Bool {
        model.error == nil && !model.isRunning && model.systemInfoResponse == nil && !model.response.isEmpty
    }

    var systemInfoPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "System info", deviceName: device.name,
                                  symbol: "info.circle", identifier: "endpoint.info.title")
                if let error = model.error {
                    systemInfoFailure(error)
                } else if hasUnrecognizedSystemInfoReply {
                    systemInfoSummaryUnavailable
                } else {
                    systemInfoRequest
                    if let response = model.systemInfoResponse {
                        SystemInfoSnapshot(response: response)
                    } else {
                        systemInfoStatus
                    }
                }
                readEndpointDetails(responseIdentifier: "endpoint.info.rawResponse",
                                    showsRawResponse: !hasUnrecognizedSystemInfoReply,
                                    showsRequestOptions: !usesReadOnlyCgminer)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var systemInfoRequest: some View {
        readEndpointPanel {
            MinerToolCommand {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Read from this miner")
                        .fleetFont(.headline)
                    systemInfoTarget
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                readEndpointButton(title: "Read system info", reloadTitle: "Read again", pendingTitle: "Reading…")
            }
        }
    }

    private var systemInfoTarget: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(usesReadOnlyCgminer ? "TCP · cgminer" : "\(endpoint.method) \(endpoint.path)")
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(FleetTheme.accent)
                .textSelection(.enabled)
                .accessibilityIdentifier("endpoint.info.request")
            Text(store.isDemo ? "System info reads are disabled in demo mode." : "Target · \(device.address)")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("endpoint.info.target")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func systemInfoFailure(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.triangle")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.warning)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.warning.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Couldn’t read system info")
                        .fleetFont(.title3, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("endpoint.info.failure.title")
                    Text(usesReadOnlyCgminer ? "Check the miner’s connection, then retry the read."
                         : "Check that the miner’s web interface is reachable, then try again.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("endpoint.info.failure.guidance")
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            Text(error)
                .fleetFont(.footnote, weight: .medium, design: .monospaced)
                .foregroundStyle(FleetTheme.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(FleetTheme.warning.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityIdentifier("endpoint.info.failure.error")

            MinerToolCommand {
                systemInfoTarget.frame(maxWidth: .infinity, alignment: .leading)
                readEndpointButton(title: "Retry read", reloadTitle: "Retry read", pendingTitle: "Reading…")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 18, border: FleetTheme.warning.opacity(0.32), cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("endpoint.info.failure")
    }

    private var systemInfoSummaryUnavailable: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "doc.text.magnifyingglass")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text("Summary unavailable")
                        .fleetFont(.title3, weight: .bold)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("endpoint.info.unavailable.title")
                    Text("The miner replied with data that Hash Fleet couldn’t summarize.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("endpoint.info.unavailable.guidance")
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            MinerToolCommand {
                systemInfoTarget.frame(maxWidth: .infinity, alignment: .leading)
                readEndpointButton(title: "Read system info", reloadTitle: "Read again", pendingTitle: "Reading…")
            }

            readEndpointRawResponse("endpoint.info.rawResponse", title: "View raw response")
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FleetTheme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 18, border: FleetTheme.accent.opacity(0.26), cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("endpoint.info.unavailable")
    }

    @ViewBuilder private var systemInfoStatus: some View {
        if model.isRunning {
            readEndpointPanel {
                MinerControlsHeader(title: "Waiting for the miner", subtitle: "Reading system info.", symbol: "clock")
            }
        } else if !store.isDemo {
            readEndpointPanel {
                MinerControlsHeader(title: "No response yet",
                                    subtitle: "The miner’s identity and readings will appear here.", symbol: "info.circle")
            }
        }
    }
}
#endif

struct SystemInfoSnapshot: View {
    let response: MinerSystemInfoResponse
    #if HASHFLEET_DESKTOP_ADAPTER
    private enum Card: CaseIterable, Identifiable {
        case identity, readings
        var id: Self { self }
    }
    #else
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            #if HASHFLEET_DESKTOP_ADAPTER
            heading
            receivedAt
            DesktopAdaptiveGrid(Card.allCases, minimumWidth: 270, columnSpacing: 12, rowSpacing: 12,
                                maximumColumns: 2) { card in
                switch card {
                case .identity: identityCard
                case .readings: readingsCard
                }
            }
            #else
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    heading
                    Spacer(minLength: 0)
                    receivedAt
                }
                VStack(alignment: .leading, spacing: 4) {
                    heading
                    receivedAt
                }
            }
            FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: FleetLayout.isMac ? 270 : 150, spacing: 12) {
                identityCard
                readingsCard
            }
            #endif
        }
        .fleetOverviewInk(FleetTheme.ink)
    }

    private var identityCard: some View {
        let info = response.info
        let hostname = MinerCapabilityPresentation.hostname(info: info)
            ?? MinerCapabilityPresentation.text(info["mdnsHostname"])
        return snapshotCard("Miner identity", symbol: "cpu", identifier: "identity") {
            #if HASHFLEET_DESKTOP_ADAPTER
            if let hostname {
                FleetSensitiveValue(title: "Hostname", value: hostname, identifier: "endpoint.info.hostname")
            } else {
                field("Hostname", value: nil, identifier: "hostname")
            }
            #else
            field("Hostname", value: hostname, identifier: "hostname")
            #endif
            field("Firmware", value: MinerCapabilityPresentation.firmwareVersion(info: info), identifier: "firmware")
            field("ASIC model", value: MinerCapabilityPresentation.asicModel(info: info, asic: nil), identifier: "asic")
            field("Board version", value: MinerCapabilityPresentation.boardVersion(info: info, asic: nil), identifier: "board")
        }
    }

    private var readingsCard: some View {
        let info = response.info
        let diagnostics = MinerDiagnosticsModel(info: info)
        return snapshotCard("Readings", symbol: "waveform.path", identifier: "readings") {
            field("Hashrate", value: FleetFormat.sensor(info, keys: "hashRate", "hashrate").map {
                FleetFormat.hashrateWithUnit($0)
            }, identifier: "hashrate")
            field("Chip temperature", value: diagnostics.thermal.primaryChipTempCelsius.map {
                FleetFormat.measurement($0, unit: "°C")
            }, identifier: "temperature")
            field("Power draw", value: FleetFormat.sensor(info, keys: "power").map {
                FleetFormat.measurement($0, unit: "W", decimals: 1)
            }, identifier: "power")
            field("Uptime", value: diagnostics.system.sessionUptimeSeconds.map {
                MinerDiagnosticsModel.formatDuration($0)
            }, identifier: "uptime")
        }
    }

    private var heading: some View {
        Text("Response snapshot")
            .fleetFont(.headline)
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetOverviewID("endpoint.info.snapshot", heading: true)
            #else
            .accessibilityAddTraits(.isHeader)
            #endif
    }

    private var receivedAt: some View {
        Text("Read at \(response.receivedAt.formatted(.dateTime.hour().minute().second()))")
            .fleetFont(.caption)
            .fleetOverviewInk(FleetTheme.secondary)
            .fleetOverviewID("endpoint.info.receivedAt")
    }

    private func snapshotCard<Content: View>(
        _ title: String, symbol: String, identifier: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text(title).fleetFont(.subheadline, weight: .semibold)
                .fleetOverviewID("endpoint.info.\(identifier).title", heading: true)
            Divider()
            content()
            #else
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityHidden(true)
            }
            .fleetFont(.subheadline, weight: .semibold)
            .accessibilityAddTraits(.isHeader)

            Divider().overlay(FleetTheme.separator)
            FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                 minimumColumnWidth: 145, spacing: 10) {
                content()
            }
            #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("endpoint.info.\(identifier)")
        #endif
    }

    private func field(_ title: String, value: String?, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .fleetFont(.caption)
                .fleetOverviewInk(FleetTheme.secondary)
            Text(value ?? MinerCapabilityPresentation.notReported)
                .fleetFont(.subheadline, weight: .semibold)
                .fleetOverviewInk(value == nil ? FleetTheme.secondary : FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .textSelection(.enabled)
                #endif
                .fleetOverviewID("endpoint.info.\(identifier)")
        }
    }
}

struct MinerSystemInfoResponse {
    let info: MinerInfo
    let receivedAt: Date

    init?(data: Data) {
        guard let info = try? JSONDecoder().decode(MinerInfo.self, from: data),
              MinerShapeValidator.isValidInfoShape(.object(info.raw)) else { return nil }

        self.info = info
        self.receivedAt = .now
    }
}
