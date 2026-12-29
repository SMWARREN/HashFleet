#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
#if !HASHFLEET_DESKTOP_ADAPTER
import Charts
#endif
import Foundation
import HashFleetCore

/// Stat card adapted from ShipSwift's `SWKPICard`: tinted icon and title, a bold value, and a
/// trailing change tag. Static, with no idle animation.
struct FleetEnergyStatCard: View {
    let title: String
    let value: String
    let symbol: String
    let tint: Color
    /// Signed percent change, nil hides the tag in favor of `note`.
    let change: Double?
    let comparison: String
    var note: String?
    /// Energy and cost going up is bad, so up is drawn in the warning color.
    var increaseIsBad = true
    let identifier: String

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 8) {
            Text(title).fleetFont(.caption).foregroundColor(FleetTheme.secondary)
            Text(value).fleetFont(.title3, weight: .bold).foregroundColor(FleetTheme.ink)
            if let change {
                FleetEnergyChangeTag(change: change, comparison: comparison, increaseIsBad: increaseIsBad)
            } else if let note {
                Text(note).fleetFont(.caption2).foregroundColor(FleetTheme.secondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.raised)
        #else
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                Text(title)
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(value)
                .fleetFont(.title3, weight: .bold, design: .rounded)
                .foregroundStyle(FleetTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let change {
                FleetEnergyChangeTag(change: change, comparison: comparison, increaseIsBad: increaseIsBad)
            } else if let note {
                Text(note)
                    .fleetFont(.caption2)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(tint.opacity(0.18), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
        #endif
    }
}

/// Delta tag adapted from ShipSwift's `SWKPIDeltaTag`.
struct FleetEnergyChangeTag: View {
    let change: Double
    let comparison: String
    let increaseIsBad: Bool

    static func text(_ change: Double) -> String {
        let rounded = (abs(change) * 10).rounded() / 10
        if rounded == 0 { return "0%" }
        return (change > 0 ? "+" : "−") + rounded.formatted(.number.precision(.fractionLength(0...1))) + "%"
    }

    private var tint: Color {
        let rounded = (abs(change) * 10).rounded() / 10
        if rounded == 0 { return FleetTheme.secondary }
        return (change > 0) == increaseIsBad ? FleetTheme.warning : FleetTheme.positive
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        HStack(spacing: 4) {
            Text(Self.text(change)).font(FleetTheme.mono(10).weight(.semibold))
            Text(comparison).fleetFont(.caption2).foregroundColor(FleetTheme.secondary).lineLimit(1)
        }.foregroundColor(tint)
        #else
        HStack(spacing: 4) {
            Image(systemName: change > 0 ? "arrow.up.right" : (change < 0 ? "arrow.down.right" : "equal"))
                .font(.system(size: 9, weight: .bold))
            Text(Self.text(change))
                .font(FleetTheme.mono(10).weight(.semibold))
            Text(comparison)
                .fleetFont(.caption2)
                .foregroundStyle(FleetTheme.secondary)
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        #endif
    }
}

@MainActor
private final class FleetEnergyDesktopAction: @unchecked Sendable {
    let perform: () -> Void
    init(_ action: @escaping () -> Void) { perform = action }
}

/// "Measured use" section: what the miners actually drew, from readings saved on this device.
/// Loads once on appear and again every few minutes, not every second.
struct FleetEnergyHistorySection: View {
    let store: FleetStore
    let rate: Double?
    let currency: String
    var onOpenTelemetrySettings: (() -> Void)?
    var allowsSavedTelemetry = false

    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var desktopTextScale
    private var usesAccessibilityLayout: Bool { desktopTextScale >= FleetTypography.expandedTextScale }
    #else
    @Environment(\.dynamicTypeSize) private var typeSize
    private var usesAccessibilityLayout: Bool { typeSize.isAccessibilitySize }
    #endif
    @State private var days: [FleetDailyEnergy] = []
    @State private var loaded = false

    private static let refreshInterval: Duration = .seconds(300)

    private var yesterday: FleetDailyEnergy? { days.dropLast().last }
    private var dayBefore: FleetDailyEnergy? { days.dropLast(2).last }
    private var previousSix: [FleetDailyEnergy] { Array(days.dropLast().suffix(6)) }
    private var hasSavedPowerReadings: Bool { days.contains { $0.coveredMinerMinutes > 0 } }
    private var canReadSavedTelemetry: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        allowsSavedTelemetry && !store.isDemo
        #else
        !store.isDemo
        #endif
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        desktopBody
        #else
        let liveWatts = FleetEnergyEstimate.capture(store: store).watts
        let efficiency = store.efficiencyReading.value
        FleetSettingsSection(content: {
            FleetSettingsRow(showsSeparator: false) {
                VStack(alignment: .leading, spacing: 14) {
                    if hasSavedPowerReadings || liveWatts != nil || efficiency != nil {
                        cards(liveWatts: liveWatts, efficiency: efficiency)
                        Divider()
                    }
                    chart
                }
            }
        }, header: {
            Text("Measured use")
        }, footer: {
            if hasSavedPowerReadings {
                Text("Measured from power readings saved on this device while Hash Fleet was running. "
                    + "Hours with no readings are left out, so days marked partial read low. "
                    + "Changes compare only fully covered days. Not a utility meter or bill.")
                    .accessibilityIdentifier("energy.history.footer")
            }
        })
        .fleetSettingsSectionIdentifier("energy.historySection")
        .task(id: store.visibleDevices.map(\.id)) { await refreshLoop() }
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private var desktopBody: some View {
        let liveWatts = FleetEnergyEstimate.capture(store: store).watts
        let efficiency = store.efficiencyReading.value
        let yesterdayKWh = yesterday.flatMap { $0.isWellCovered ? $0.kWh : nil }
        let dayBeforeKWh = dayBefore.flatMap { $0.isWellCovered ? $0.kWh : nil }
        let covered = previousSix.filter(\.isWellCovered)
        let weekAverageWatts = covered.isEmpty ? nil : covered.compactMap(\.averageWatts).reduce(0, +) / Double(covered.count)
        return FleetSettingsSection("Measured use") {
            FleetSettingsRow(showsSeparator: false) {
                VStack(alignment: .leading, spacing: 14) {
                    if hasSavedPowerReadings || liveWatts != nil || efficiency != nil {
                        VStack(alignment: .leading, spacing: 10) {
                            if hasSavedPowerReadings {
                                FleetEnergyStatCard(title: "Yesterday",
                                    value: yesterdayKWh.map { Self.kWh($0) }
                                        ?? (yesterday.flatMap { $0.coveredMinerMinutes > 0 ? Self.kWh($0.kWh) + " partial" : nil } ?? "—"),
                                    symbol: "bolt", tint: FleetTheme.warning,
                                    change: FleetEnergyComparison.percentChange(current: yesterdayKWh, baseline: dayBeforeKWh),
                                    comparison: "vs day before",
                                    note: yesterdayKWh == nil ? "Not enough readings for a full day yet" : "Day before not fully covered",
                                    identifier: "energy.history.yesterday")
                                FleetEnergyStatCard(title: "Yesterday's cost", value: costText(yesterdayKWh),
                                    symbol: "currency", tint: FleetTheme.positive,
                                    change: rate == nil ? nil : FleetEnergyComparison.percentChange(current: yesterdayKWh, baseline: dayBeforeKWh),
                                    comparison: "vs day before", note: rate == nil ? "Set your rate above" : "Needs two full days",
                                    identifier: "energy.history.yesterdayCost")
                            }
                            if hasSavedPowerReadings || liveWatts != nil {
                                FleetEnergyStatCard(title: "Power now", value: liveWatts.map { Self.watts($0) } ?? "—",
                                    symbol: "gauge", tint: FleetTheme.warning,
                                    change: FleetEnergyComparison.percentChange(current: liveWatts, baseline: weekAverageWatts),
                                    comparison: "vs 7-day avg", note: hasSavedPowerReadings ? "Needs a full day of readings" : nil,
                                    identifier: "energy.history.powerNow")
                            }
                            if hasSavedPowerReadings || efficiency != nil {
                                FleetEnergyStatCard(title: "Efficiency", value: efficiency.map { $0.formatted(.number.precision(.fractionLength(1))) + " J/TH" } ?? "—",
                                    symbol: "leaf", tint: FleetTheme.positive,
                                    change: nil, comparison: "", note: "Lower is better",
                                    identifier: "energy.history.efficiency")
                            }
                        }
                        Divider()
                    }
                    desktopChart
                    if hasSavedPowerReadings {
                        Text("Measured from power readings saved on this device. Partial days may read low. This is not a utility meter or bill.")
                            .fleetFont(.footnote).foregroundColor(FleetTheme.secondary)
                    }
                }
            }
        }
        .fleetSettingsSectionIdentifier("energy.historySection")
        .task(id: store.visibleDevices.map(\.id)) { await refreshLoop() }
    }

    @ViewBuilder private var desktopChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Last 7 days").fleetFont(.subheadline, weight: .semibold)
            let total = days.map(\.kWh).reduce(0, +)
            if total > 0 { Text(Self.kWh(total) + " measured").fleetFont(.caption2).foregroundColor(FleetTheme.secondary) }
            if !loaded {
                ProgressView("Loading measured use").frame(maxWidth: .infinity, minHeight: 140)
            } else if !hasSavedPowerReadings {
                let storageOff = !store.isDemo && !store.preferences.telemetryStorageEnabled
                Text(storageOff ? "Telemetry storage is off" : "No saved power readings yet")
                    .fleetFont(.subheadline, weight: .semibold)
                Text(storageOff
                    ? "Turn on Store telemetry history to save future power readings on this device."
                    : (store.isDemo
                       ? "Demo shows simulated power. Measured use comes from readings saved from connected miners."
                       : "The chart fills in as Hash Fleet saves power readings from your connected miners."))
                    .fleetFont(.footnote).foregroundColor(FleetTheme.secondary)
                if storageOff, let onOpenTelemetrySettings {
                    let preferencesAction = FleetEnergyDesktopAction(onOpenTelemetrySettings)
                    Button("Open telemetry settings") { preferencesAction.perform() }
                        .desktopSidebarControl("Open telemetry settings", id: "energy.history.empty.preferences")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            } else {
                FleetEnergyHistoryChart(days: days)
            }
        }
    }
    #else
    private func cards(liveWatts: Double?, efficiency: Double?) -> some View {
        let yesterdayKWh = yesterday.flatMap { $0.isWellCovered ? $0.kWh : nil }
        let dayBeforeKWh = dayBefore.flatMap { $0.isWellCovered ? $0.kWh : nil }
        let covered = previousSix.filter(\.isWellCovered)
        let weekAverageWatts = covered.isEmpty ? nil : covered.compactMap(\.averageWatts).reduce(0, +) / Double(covered.count)
        let maximumColumns = hasSavedPowerReadings ? 4 : 2
        return FleetMinerDetailGrid(maximumColumns: usesAccessibilityLayout ? 1 : maximumColumns,
                                    minimumColumnWidth: 140, spacing: 10) {
            if hasSavedPowerReadings {
                FleetEnergyStatCard(
                    title: "Yesterday",
                    value: yesterdayKWh.map { Self.kWh($0) }
                        ?? (yesterday.flatMap { $0.coveredMinerMinutes > 0 ? Self.kWh($0.kWh) + " partial" : nil } ?? "—"),
                    symbol: "bolt.fill",
                    tint: FleetSidebarTileTint.yellow.color,
                    change: FleetEnergyComparison.percentChange(current: yesterdayKWh, baseline: dayBeforeKWh),
                    comparison: "vs day before",
                    note: yesterdayKWh == nil ? "Not enough readings for a full day yet" : "Day before not fully covered",
                    identifier: "energy.history.yesterday"
                )
                FleetEnergyStatCard(
                    title: "Yesterday's cost",
                    value: costText(yesterdayKWh),
                    symbol: "dollarsign.circle.fill",
                    tint: FleetSidebarTileTint.green.color,
                    change: rate == nil ? nil
                        : FleetEnergyComparison.percentChange(current: yesterdayKWh, baseline: dayBeforeKWh),
                    comparison: "vs day before",
                    note: rate == nil ? "Set your rate above" : "Needs two full days",
                    identifier: "energy.history.yesterdayCost"
                )
            }
            if hasSavedPowerReadings || liveWatts != nil {
                FleetEnergyStatCard(
                    title: "Power now",
                    value: liveWatts.map { Self.watts($0) } ?? "—",
                    symbol: "gauge.with.dots.needle.67percent",
                    tint: FleetSidebarTileTint.orange.color,
                    change: FleetEnergyComparison.percentChange(current: liveWatts, baseline: weekAverageWatts),
                    comparison: "vs 7-day avg",
                    note: hasSavedPowerReadings ? "Needs a full day of readings" : nil,
                    identifier: "energy.history.powerNow"
                )
            }
            if hasSavedPowerReadings || efficiency != nil {
                FleetEnergyStatCard(
                    title: "Efficiency",
                    value: efficiency.map {
                        $0.formatted(.number.precision(.fractionLength(1))) + " J/TH"
                    } ?? "—",
                    symbol: "leaf.fill",
                    tint: FleetSidebarTileTint.teal.color,
                    change: nil,
                    comparison: "",
                    note: efficiency != nil ? "Lower is better" : "Needs power and hashrate from every online miner",
                    identifier: "energy.history.efficiency"
                )
            }
        }
    }

    @ViewBuilder
    private var chart: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Last 7 days")
                    .fleetFont(.subheadline, weight: .semibold)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                let total = days.map(\.kWh).reduce(0, +)
                if total > 0 {
                    Text(Self.kWh(total) + " measured")
                        .fleetFont(.caption2)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            if !loaded {
                ProgressView("Loading measured use")
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else if !hasSavedPowerReadings {
                emptyHistory
            } else {
                #if HASHFLEET_DESKTOP_ADAPTER
                FleetEnergyHistoryChart(days: days)
                    .accessibilityIdentifier("energy.history.chart")
                #else
                Chart(days) { day in
                    BarMark(
                        x: .value("Day", day.day, unit: .day),
                        y: .value("kWh", day.kWh)
                    )
                    .foregroundStyle(FleetSidebarTileTint.yellow.color.opacity(day.isWellCovered ? 1 : 0.4))
                    .cornerRadius(4)
                    .annotation(position: .top, spacing: 2) {
                        if !day.isWellCovered, day.coveredMinerMinutes > 0 {
                            Text(day.isToday ? "so far" : "partial")
                                .font(.system(size: 8, weight: .medium))
                                .foregroundStyle(FleetTheme.secondary)
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine().foregroundStyle(FleetTheme.separator)
                        AxisValueLabel {
                            if let kWh = value.as(Double.self) { Text(kWh.formatted(.number.precision(.fractionLength(0...1)))) }
                        }
                    }
                }
                .chartYAxisLabel("kWh")
                .frame(height: 160)
                .accessibilityLabel("Measured energy per day for the last 7 days")
                .accessibilityValue(days.map { day in
                    "\(day.day.formatted(.dateTime.weekday(.wide))): \(Self.kWh(day.kWh))"
                        + (day.isWellCovered ? "" : (day.isToday ? " so far" : ", partial"))
                }.joined(separator: "; "))
                .accessibilityIdentifier("energy.history.chart")
                #endif
            }
        }
    }

    private var emptyHistory: some View {
        let storageOff = !store.isDemo && !store.preferences.telemetryStorageEnabled
        let title = storageOff ? "Telemetry storage is off" : "No saved power readings yet"
        let detail = storageOff
            ? "Turn on Store telemetry history to save future power readings on this device."
            : (store.isDemo
               ? "Demo shows simulated power. Measured use comes from readings saved from connected miners."
               : "The chart fills in as Hash Fleet saves power readings from your connected miners.")
        let layout = FleetLayout.isMac && !usesAccessibilityLayout
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 14))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
        return layout {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: storageOff ? "internaldrive" : "chart.bar")
                    .fleetFont(.headline, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 38, height: 38)
                    .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .fleetFont(.subheadline, weight: .semibold)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("energy.history.empty.title")
                    Text(detail)
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("energy.history.empty.detail")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if storageOff, let onOpenTelemetrySettings {
                #if HASHFLEET_DESKTOP_ADAPTER
                Button("Open telemetry settings", action: onOpenTelemetrySettings)
                    .desktopSidebarControl("Open telemetry settings", id: "energy.history.empty.preferences",
                                           help: "Open telemetry storage preferences")
                    .frame(maxWidth: .infinity, minHeight: 44)
                #else
                Button("Open telemetry settings", systemImage: "slider.horizontal.3", action: onOpenTelemetrySettings)
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact,
                                                        fullWidth: !FleetLayout.isMac || usesAccessibilityLayout))
                    .accessibilityIdentifier("energy.history.empty.preferences")
                #endif
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(FleetTheme.ink)
        .fleetCard(padding: 12, fill: FleetTheme.raised, border: FleetTheme.accent.opacity(0.20), cornerRadius: 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("energy.history.empty")
    }
    #endif

    private func costText(_ kWh: Double?) -> String {
        guard let rate else { return "—" }
        guard let kWh else { return "—" }
        let cost = kWh * rate
        return cost.isFinite ? cost.formatted(.currency(code: currency)) : "—"
    }

    private func refreshLoop() async {
        while !Task.isCancelled {
            await load()
            try? await Task.sleep(for: Self.refreshInterval)
        }
    }

    private func load() async {
        let devices = store.visibleDevices
        guard canReadSavedTelemetry, !devices.isEmpty else {
            days = FleetDailyEnergyBuilder.build(minutes: [], minerCount: devices.count)
            loaded = true
            return
        }
        let calendar = Calendar.current
        let now = Date.now
        let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
        await MinerTelemetryDatabase.shared.flushReadings()
        let minutes = await MinerTelemetryDatabase.shared.getPowerMinutes(
            minerIds: devices.map(\.id.uuidString), since: start, until: now
        )
        guard !Task.isCancelled else { return }
        days = FleetDailyEnergyBuilder.build(minutes: minutes, minerCount: devices.count, now: now, calendar: calendar)
        loaded = true
    }

    static func kWh(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(value < 10 ? 2 : 1)))) kWh"
    }

    static func watts(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0...3)))) W"
    }
}
