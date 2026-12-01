import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    private var hasUnrecognizedWiFiReply: Bool {
        model.error == nil && !model.isRunning && model.wifiNetworks == nil && !model.response.isEmpty
    }

    var wifiScanPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Wi-Fi scan", deviceName: device.name, symbol: "wifi", identifier: "endpoint.wifi.title")
                if let error = model.error {
                    readEndpointFailure(
                        title: "Wi-Fi scan failed",
                        guidance: "Check that you can reach the miner, then try again.",
                        reason: error, retryTitle: "Retry scan", pendingTitle: "Scanning…", identifier: "endpoint.wifi.failure"
                    )
                } else if hasUnrecognizedWiFiReply {
                    wifiScanOutcome(
                        title: "Network list unavailable",
                        guidance: "The miner replied, but Hash Fleet couldn’t read a list of Wi-Fi networks from the response.",
                        symbol: "doc.text.magnifyingglass", identifier: "endpoint.wifi.unavailable", showsRawResponse: true
                    )
                } else if !model.isRunning, model.wifiNetworks?.isEmpty == true {
                    wifiScanOutcome(
                        title: "No networks found",
                        guidance: "The miner finished scanning. Check that your access point is on and within range of the miner.",
                        symbol: "antenna.radiowaves.left.and.right", identifier: "endpoint.wifi.empty"
                    )
                } else {
                    wifiScanRequest
                    wifiScanResults
                }
                readEndpointDetails(responseIdentifier: "endpoint.wifi.rawResponse", showsRawResponse: !hasUnrecognizedWiFiReply)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var wifiScanRequest: some View {
        readEndpointPanel {
            MinerToolCommand {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Scan from this miner").fleetFont(.headline)
                    Text(store.isDemo ? "Scanning is unavailable in demo mode." :
                        "Find networks in range without changing the miner’s Wi-Fi settings.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                readEndpointButton(title: "Scan networks", reloadTitle: "Scan again", pendingTitle: "Scanning…")
            }
        }
    }

    private func wifiScanOutcome(
        title: LocalizedStringKey, guidance: LocalizedStringKey, symbol: String, identifier: String,
        showsRawResponse: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            MinerToolCommand {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: symbol)
                        .fleetFont(.title3, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 44, height: 44)
                        .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(title)
                            .fleetFont(.title3, weight: .bold)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("\(identifier).title")
                        Text(guidance)
                            .fleetFont(.subheadline)
                            .foregroundStyle(FleetTheme.secondary)
                            .accessibilityIdentifier("\(identifier).guidance")
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                readEndpointButton(title: "Scan networks", reloadTitle: "Scan again", pendingTitle: "Scanning…")
            }

            if showsRawResponse {
                readEndpointRawResponse("endpoint.wifi.rawResponse", title: "View raw response")
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FleetTheme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 18, border: FleetTheme.accent.opacity(0.26), cornerRadius: 18)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private var wifiScanResults: some View {
        readEndpointPanel {
            Text("Nearby networks")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("endpoint.wifi.results")

            if model.isRunning {
                wifiScanStatus("Scanning for networks…", detail: "Waiting for the miner to finish.", symbol: "wifi")
            } else if let networks = model.wifiNetworks, !networks.isEmpty {
                Text("Strongest signal first")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                VStack(spacing: 0) {
                    ForEach(networks) { network in
                        Divider().overlay(FleetTheme.separator)
                        WiFiScanNetworkRow(network: network)
                    }
                }
            } else {
                wifiScanStatus("Ready to scan", detail: "Network names and signal strength appear here after a scan.",
                               symbol: "wifi")
            }
        }
    }

    private func wifiScanStatus(_ title: String, detail: String, symbol: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fleetFont(.subheadline, weight: .semibold)
                Text(detail).fleetFont(.subheadline).foregroundStyle(FleetTheme.secondary)
            }
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 6)
    }
}

private struct WiFiScanNetworkRow: View {
    let network: MinerWiFiNetwork
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Label {
                Text(network.name.isEmpty ? "Hidden network" : network.name)
                    .fleetFont(.subheadline, weight: .semibold)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "wifi")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 28, height: 28)
                    .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(network.signal.map { "\($0.formatted()) dBm" } ?? "Signal unavailable")
                .fleetFont(.caption, weight: .medium, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("endpoint.wifi.network.\(network.id)")
    }
}

struct MinerWiFiNetwork: Identifiable {
    let id: Int
    let name: String
    let signal: Int?

    static func scanResponse(_ data: Data) -> [Self]? {
        guard let json = try? JSONDecoder().decode(JSONValue.self, from: data),
              let rows = json["networks"]?.arrayValue ?? json.arrayValue else { return nil }

        let networks = rows.enumerated().compactMap { index, item -> Self? in
            guard case let .string(name) = item["ssid"] else { return nil }
            let signal = item["rssi"]?.doubleValue.flatMap { Int(exactly: $0) }
            return Self(id: index, name: name, signal: signal)
        }
        guard rows.isEmpty || !networks.isEmpty else { return nil }
        return networks.sorted { first, second in
            let firstSignal = first.signal ?? Int.min
            let secondSignal = second.signal ?? Int.min
            return firstSignal == secondSignal ? first.id < second.id : firstSignal > secondSignal
        }
    }
}
