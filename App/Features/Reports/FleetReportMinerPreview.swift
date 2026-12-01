import SwiftUI

struct FleetReportMinerPreview: View {
    let miner: FleetReportSnapshot.Miner
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(miner.label)
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            Label(miner.connection.rawValue, systemImage: connectionSymbol)
                .fleetFont(.subheadline, weight: .semibold)
            Text(miner.freshness.rawValue)
                .fleetFont(.caption)
                .foregroundStyle(miner.isCurrent ? FleetTheme.secondary : FleetTheme.warning)
            Text("Observed \(observationTime)")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
            if !miner.isCurrent {
                Text("Last-known / unconfirmed readings. Excluded from subtotals.")
                    .fleetFont(.caption).foregroundStyle(FleetTheme.warning)
            }
            Divider()
            FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 115, spacing: 10) {
                reading("Hashrate", value: FleetReportSnapshot.formattedHashrate(miner.hashrateGHs))
                metric("Power", value: miner.powerWatts, unit: "W")
                metric("Chip temperature", value: miner.temperatureCelsius, unit: "°C")
                metric("Fan", value: miner.fanRPM, unit: "RPM")
                metric("Uptime", value: miner.uptimeSeconds, unit: "sec")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.surface, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fleetReport.miner.\(miner.id)")
    }

    private var connectionSymbol: String {
        switch miner.connection {
        case .online: "checkmark.circle"
        case .offline: "wifi.slash"
        case .unknown: "questionmark.circle"
        }
    }

    private var observationTime: String {
        guard let date = miner.observedAt, date.timeIntervalSince1970.isFinite else { return "Unknown" }
        return date.formatted(.dateTime.month(.abbreviated).day().year().hour().minute().second())
    }

    private func metric(_ title: String, value: Double?, unit: String) -> some View {
        reading(title, value: FleetReportSnapshot.usable(value).map {
            "\(FleetFormat.number($0, decimals: 1)) \(unit)"
        } ?? "Not reported")
    }

    private func reading(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
            Text(value)
                .fleetFont(.subheadline, weight: .semibold)
                .monospacedDigit()
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
