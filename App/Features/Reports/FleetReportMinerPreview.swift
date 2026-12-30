#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
import Foundation
import HashFleetCore

/// Local display formatting only. Exports continue to use the snapshot's UTC timestamps and numbers.
enum FleetReportDesktopFormat {
    static func date(_ date: Date?) -> String {
        guard let date, date.timeIntervalSince1970.isFinite else { return "Unknown" }
        return DateFormatter.localizedString(from: date, dateStyle: .medium, timeStyle: .medium)
    }

    static func metric(_ value: Double?, unit: String) -> String {
        guard let value = FleetReportSnapshot.usable(value) else { return "Not reported" }
        return "\(FleetFormat.number(value, decimals: 1)) \(unit)"
    }
}
#else
import SwiftUI
#endif

struct FleetReportMinerPreview: View {
    let miner: FleetReportSnapshot.Miner
#if HASHFLEET_DESKTOP_ADAPTER
    private enum Reading: String, CaseIterable, Identifiable {
        case hashrate = "Hashrate", power = "Power", temperature = "Chip temperature", fan = "Fan", uptime = "Uptime"
        var id: Self { self }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(miner.label).fleetFont(.headline)
            HStack(spacing: 7) {
                FleetOverviewGlyph(kind: miner.connection == .online ? .check : .warning)
                Text(miner.connection.rawValue).fleetFont(.subheadline, weight: .semibold)
            }
            Text(miner.freshness.rawValue).fleetFont(.caption)
                .foregroundColor(miner.isCurrent ? FleetTheme.secondary : FleetTheme.warning)
            Text("Observed \(FleetReportDesktopFormat.date(miner.observedAt))")
                .fleetFont(.caption).foregroundColor(FleetTheme.secondary)
            if !miner.isCurrent {
                Text("Last-known / unconfirmed readings. Excluded from subtotals.")
                    .fleetFont(.caption).foregroundColor(FleetTheme.warning)
            }
            FleetSettingsSeparator()
            DesktopAdaptiveGrid(Reading.allCases, minimumWidth: 115, columnSpacing: 10,
                                rowSpacing: 10, maximumColumns: 2) { reading in
                VStack(alignment: .leading, spacing: 2) {
                    Text(reading.rawValue).fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                    Text(value(for: reading)).fleetFont(.subheadline, weight: .semibold)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, borderWidth: 0, cornerRadius: 18)
        .fleetOverviewID("fleetReport.miner.\(miner.id)")
    }

    private func value(for reading: Reading) -> String {
        switch reading {
        case .hashrate: FleetReportSnapshot.formattedHashrate(miner.hashrateGHs)
        case .power: FleetReportDesktopFormat.metric(miner.powerWatts, unit: "W")
        case .temperature: FleetReportDesktopFormat.metric(miner.temperatureCelsius, unit: "°C")
        case .fan: FleetReportDesktopFormat.metric(miner.fanRPM, unit: "RPM")
        case .uptime: FleetReportDesktopFormat.metric(miner.uptimeSeconds, unit: "sec")
        }
    }
#else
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
#endif
}
