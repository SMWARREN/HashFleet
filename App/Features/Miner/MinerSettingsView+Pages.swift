#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

/// A projection of reported display settings, not defaults for editable controls.
struct MinerDisplayReadings {
    let rotation: Int?
    let inverted: Bool?
    let timeout: Int?

    init(raw: [String: JSONValue]) {
        let rotation = raw["rotation"]?.doubleValue.flatMap(Int.init(exactly:))
        self.rotation = rotation.flatMap { MinerTuningDraft.displayAngles.contains($0) ? $0 : nil }
        inverted = raw["invertscreen"]?.boolValue
        let timeout = raw["displayTimeout"]?.doubleValue.flatMap(Int.init(exactly:))
        self.timeout = timeout.flatMap { MinerTuningDraft.displayTimeoutBounds.contains($0) ? $0 : nil }
    }

    var isComplete: Bool { rotation != nil && inverted != nil && timeout != nil }
}

enum MinerDisplayField: String, CaseIterable, Identifiable {
    case rotation, inversion, timeout

    var id: Self { self }
    var identifier: String { "settings.display.\(rawValue)" }
    var title: String {
        switch self {
        case .rotation: "Screen rotation"
        case .inversion: "Screen colors"
        case .timeout: "Display timeout"
        }
    }
    var symbol: String {
        switch self {
        case .rotation: "rotate.right"
        case .inversion: "circle.lefthalf.filled"
        case .timeout: "clock"
        }
    }
    func subtitle(readOnly: Bool) -> String {
        switch self {
        case .rotation: readOnly ? "Reported orientation of the miner’s screen." : "Set the orientation of the miner’s screen."
        case .inversion: readOnly ? "Whether the display swaps light and dark pixels." : "Swap light and dark pixels on the display."
        case .timeout: readOnly ? "Reported time until the idle screen turns off." : "Set when the idle screen turns off."
        }
    }
}

/// The original grid, card chrome and copy. Only the fields and their actions depend on the backend.
struct MinerDisplaySettingsFields<Fields: View, Save: View>: View {
    let readOnly: Bool
    @ViewBuilder let fields: (MinerDisplayField) -> Fields
    @ViewBuilder let save: (MinerDisplayField) -> Save

    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopAdaptiveGrid(MinerDisplayField.allCases, minimumWidth: 270,
                            columnSpacing: 12, rowSpacing: 12, maximumColumns: 3) { field in
            card(field)
        }
        #else
        FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 3 : 1,
                             minimumColumnWidth: 270, spacing: 12) {
            card(.rotation)
            card(.inversion)
            card(.timeout)
        }
        #endif
    }

    private func card(_ field: MinerDisplayField) -> some View {
        VStack(alignment: .leading, spacing: FleetLayout.isMac ? 10 : 8) {
            MinerControlsHeader(title: field.title, subtitle: field.subtitle(readOnly: readOnly), symbol: field.symbol)
            fields(field)
            if !readOnly && FleetLayout.isMac { Spacer(minLength: 0) }
            save(field)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: FleetSurfaceSpacing.cardInset, border: FleetTheme.separator, cornerRadius: 20)
    }
}

/// The original General cards. The backend supplies the fields and save controls, not another page.
struct MinerGeneralSettingsFields<Hostname: View, Interval: View, NameAction: View, IntervalAction: View>: View {
    let statsFrequency: Int?
    var readOnly = false
    @ViewBuilder let hostname: () -> Hostname
    @ViewBuilder let interval: () -> Interval
    @ViewBuilder let saveHostname: () -> NameAction
    @ViewBuilder let saveInterval: () -> IntervalAction

    #if HASHFLEET_DESKTOP_ADAPTER
    private enum Field: String, CaseIterable, Identifiable {
        case hostname, history
        var id: Self { self }
    }
    #else
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopAdaptiveGrid(Field.allCases, minimumWidth: 340, columnSpacing: 14, rowSpacing: 14, maximumColumns: 2) { field in
            switch field {
            case .hostname: hostnameCard
            case .history: historyCard
            }
        }
        #else
        FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                             minimumColumnWidth: 340, spacing: 14) {
            hostnameCard
            historyCard
        }
        #endif
    }

    private var hostnameCard: some View {
        card("Network identity", subtitle: "Identify this miner on your network.", symbol: "network") {
            hostname()
        } action: {
            saveHostname()
        }
    }

    private var historyCard: some View {
        let subtitle = readOnly ? "See how often the miner logs readings." : "Set how often the miner logs readings."
        return card("On-device history", subtitle: subtitle, symbol: "clock") {
            interval()
            historyEstimate
        } action: {
            saveInterval()
        }
    }

    private func card<Content: View, Action: View>(
        _ title: String,
        subtitle: String,
        symbol: String,
        @ViewBuilder content: () -> Content,
        @ViewBuilder action: () -> Action
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerControlsHeader(title: title, subtitle: subtitle, symbol: symbol)
            content()
            if !readOnly { Spacer(minLength: 0) }
            action()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: FleetSurfaceSpacing.cardInset, border: FleetTheme.separator, cornerRadius: 20)
    }

    private var historyEstimate: some View {
        let retained = statsFrequency.flatMap(MinerTuningDraft.statsHistoryLabel)
        let absent = readOnly ? MinerCapabilityPresentation.notReported : "Choose an interval"
        let value = retained.map { "About \($0)" } ?? (statsFrequency == 0 ? "Logging off" : absent)
        return VStack(alignment: .leading, spacing: 4) {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text("Estimated history").fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.chartThird)
            #else
            Label("Estimated history", systemImage: "chart.line.uptrend.xyaxis")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.chartThird)
            #endif
            Text(value)
                .fleetFont(.title3, weight: .semibold)
                .fleetOverviewInk(FleetTheme.ink)
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("settings.general.retention")
                #endif
            if retained != nil {
                Text("Roughly \(MinerTuningDraft.statsHistorySampleCount) samples · clears on restart")
                    .fleetFont(.caption)
                    .fleetOverviewInk(FleetTheme.secondary)
            } else if statsFrequency == 0 {
                Text("The miner stops logging and frees its statistics buffer.")
                    .fleetFont(.caption)
                    .fleetOverviewInk(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        #if HASHFLEET_DESKTOP_ADAPTER
        .fleetCard(padding: 12, fill: FleetTheme.chartThird.opacity(0.09), borderWidth: 0, cornerRadius: 12)
        #else
        .padding(12)
        .background(FleetTheme.chartThird.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings.general.retention")
        #endif
    }
}

struct MinerGeneralHistoryHelp: View {
    private let title = "About on-device history"

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopDisclosure(title: title, identifier: "settings.general.historyHelp") { explanation }
            .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 16)
        #else
        DisclosureGroup {
            explanation.padding(.top, 6)
        } label: {
            Text(title)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
                .frame(minHeight: 44, alignment: .leading)
        }
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 16)
        #endif
    }

    private var explanation: some View {
        Text("The miner stores these readings for its own charts. "
             + "Hash Fleet’s Realtime miner readings setting is separate. "
             + "Firmware support and sample thinning affect how much history the miner keeps.")
            .fleetFont(.caption)
            .fleetOverviewInk(FleetTheme.secondary)
    }
}

#if HASHFLEET_DESKTOP_ADAPTER
/// Observation for the selected saved identity. There is no implicit probe or write.
struct DesktopMinerSettingsSnapshot {
    let info: MinerInfo?
    let isDemo: Bool
    let source: String

    @MainActor init(device: MinerDevice, store: FleetStore) {
        isDemo = store.isDemo
        let snapshot = store.snapshot(for: device.id)
        if isDemo {
            info = snapshot?.info
            source = "Simulated readings. No miner was contacted."
        } else if let report = store.capabilities.report(for: device), report.infoStatus == .supported,
                  let readback = report.info, report.checkedAt >= (snapshot?.updatedAt ?? .distantPast) {
            info = readback
            let detail = MinerSnapshotFreshness(updatedAt: report.checkedAt)?.accessibilityLabel ?? "Time unavailable"
            source = "Last compatibility check: \(detail)"
        } else if let snapshot, let observed = snapshot.info {
            info = observed
            if snapshot.isCached || snapshot.error != nil {
                source = "Saved snapshot. Readings may be stale."
            } else if let freshness = MinerSnapshotFreshness(updatedAt: snapshot.updatedAt) {
                source = "Last reported snapshot. \(freshness.accessibilityLabel)"
            } else {
                source = "Saved snapshot. The reading time is unavailable."
            }
        } else {
            info = nil
            source = "No readings have been reported for this miner."
        }
    }
}

struct MinerCoolingSettingsReadingsPage: View {
    let device: MinerDevice
    let store: FleetStore

    static func isAvailable(for device: MinerDevice) -> Bool {
        device.kind == .espMiner && MinerDriverCapabilities.forFamily(device.firmwareFamily).canSetFan
    }

    var body: some View {
        let snapshot = DesktopMinerSettingsSnapshot(device: device, store: store)
        let values = MinerCoolingSettingsReadback(info: snapshot.info, savedFamily: device.firmwareFamily)
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                MinerCoolingOverview(info: snapshot.info, minerName: device.name, isDemo: snapshot.isDemo, isCurrent: false)
                Text(snapshot.source)
                    .desktopTextAccessibility(id: "settings.cooling.source")
                    .fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
                MinerControlsCard {
                    MinerControlsHeader(title: "Fan settings", subtitle: "Reported settings only. Changes are unavailable on Windows.", symbol: "fan")
                    coolingValue("Fan mode", values.mode, id: "mode")
                    if values.showsConfiguredFields {
                        coolingValue("Temperature target", values.target, id: "target")
                        coolingValue("Manual fan speed", values.manual, id: "manual")
                        coolingValue("Minimum fan speed", values.minimum, id: "minimum")
                    }
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
    }

    private func coolingValue(_ label: String, _ value: String?, id: String) -> some View {
        let text = value ?? "Not reported"
        return VStack(alignment: .leading, spacing: 4) {
            Text(label).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
            Text(text).desktopTextAccessibility(id: "settings.cooling.reported.\(id)", spokenText: "\(label), \(text)")
                .fleetFont(.body, weight: .semibold).fleetOverviewInk(FleetTheme.ink)
        }
    }
}

struct MinerCoolingSettingsReadback {
    let mode: String?
    let target: String?
    let manual: String?
    let minimum: String?
    let showsConfiguredFields: Bool

    init(info: MinerInfo?, savedFamily: String?) {
        let raw = info?.raw ?? [:]
        let family = (raw["firmwareFamily"]?.stringValue ?? savedFamily ?? "").lowercased()
        showsConfiguredFields = family != "canaan" && family != "canaannano3"
        let automatic = raw["autofanspeed"].flatMap { flag -> Bool? in
            if case .bool(let value) = flag { return value }
            guard let mode = flag.doubleValue.flatMap(Int.init(exactly:)), (0...2).contains(mode) else { return nil }
            return mode != 0
        }
        mode = showsConfiguredFields ? automatic.map { $0 ? "Automatic" : "Manual" } : nil
        target = Self.read(raw["temptarget"] ?? raw["pidTargetTemp"], bounds: MinerTuningDraft.coolingTargetBounds, unit: "°C")
        manual = Self.read(raw["manualFanSpeed"], bounds: MinerTuningDraft.manualFanSpeedBounds, unit: "%")
        minimum = Self.read(raw["minFanSpeed"], bounds: MinerTuningDraft.minimumFanSpeedBounds, unit: "%")
    }

    private static func read(_ field: JSONValue?, bounds: ClosedRange<Int>, unit: String) -> String? {
        guard let field else { return nil }
        if case .bool = field { return nil }
        guard let value = field.doubleValue.flatMap(Int.init(exactly:)), bounds.contains(value) else { return nil }
        return "\(value) \(unit)"
    }
}

/// Passive readback. This page never loads information from a miner on entry.
struct MinerDisplaySettingsReadingsPage: View {
    let device: MinerDevice
    @Bindable var store: FleetStore
    let canCheckCompatibility: Bool

    static func isAvailable(for device: MinerDevice) -> Bool {
        device.kind == .espMiner && !MinerDriverCapabilities.forFamily(device.firmwareFamily).isReadOnly
    }

    var body: some View {
        let report = store.isDemo ? nil : store.capabilities.report(for: device)
        let checkedInfo = report?.infoStatus == .supported ? report?.info : nil
        let info = store.isDemo ? store.snapshot(for: device.id)?.info : checkedInfo
        let readings = MinerDisplayReadings(raw: info?.raw ?? [:])
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                masthead
                Text(sourceLine(checkedAt: checkedInfo == nil ? nil : report?.checkedAt))
                    .fleetOverviewID("settings.display.source")
                    .fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
                MinerDisplaySettingsFields(readOnly: true) { field in
                    let value = label(for: field, readings: readings) ?? MinerCapabilityPresentation.notReported
                    Text(value).desktopTextAccessibility(id: field.identifier, spokenText: "\(field.title), \(value)")
                        .fleetFont(.body, weight: .semibold).foregroundColor(FleetTheme.ink)
                } save: { _ in
                    EmptyView()
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
    }

    private var masthead: some View {
        HStack(alignment: .top, spacing: 12) {
            FleetOverviewGlyph(kind: .settings, tint: FleetTheme.accent, size: 27)
            VStack(alignment: .leading, spacing: 5) {
                Text("Display").fleetOverviewID("settings.display.title", heading: true)
                    .fleetFont(.largeTitle, weight: .bold)
                Text(device.name).fleetOverviewID("settings.display.miner")
                    .fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
                Text(store.isDemo ? "DEMO · READ ONLY" : "Read only on Windows")
                    .fleetOverviewID("settings.display.availability")
                    .fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
    }

    private func sourceLine(checkedAt: Date?) -> String {
        if store.isDemo { return "This page shows simulated settings." }
        if let checkedAt { return "Last checked: \(checkedAt.formatted(date: .abbreviated, time: .shortened))" }
        return canCheckCompatibility
            ? "No display reading is available. Use Check compatibility from the miner page."
            : "No display reading is available in this offline workspace."
    }

    private func label(for field: MinerDisplayField, readings: MinerDisplayReadings) -> String? {
        switch field {
        case .rotation: return readings.rotation.map { "\($0)°" }
        case .inversion: return readings.inverted.map { $0 ? "Inverted" : "Normal" }
        case .timeout:
            guard let minutes = readings.timeout else { return nil }
            switch minutes {
            case -1: return "Always on"
            case 0: return "Off"
            case 1: return "1 minute"
            default: return "\(minutes) minutes"
            }
        }
    }
}

/// This checkpoint can inspect existing firmware settings but has no device-write transport.
struct MinerGeneralSettingsReadingsPage: View {
    let device: MinerDevice
    @Bindable var store: FleetStore
    let canCheckCompatibility: Bool

    static func isAvailable(for device: MinerDevice) -> Bool {
        device.kind == .espMiner && !MinerDriverCapabilities.forFamily(device.firmwareFamily).isReadOnly
    }

    var body: some View {
        // Reports are bound to the exact address, unlike the older cached telemetry keyed by UUID.
        let report = store.isDemo ? nil : store.capabilities.report(for: device)
        let info = store.isDemo ? store.snapshot(for: device.id)?.info : (report?.infoStatus == .supported ? report?.info : nil)
        let parsedInterval = MinerTuningDraft.reportedStatsFrequency(info?.raw["statsFrequency"])
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                masthead
                if store.isDemo {
                    Text("This page shows simulated settings.").fleetOverviewID("settings.general.source")
                        .fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
                } else if let report, info != nil {
                    Text("Last checked: \(report.checkedAt.formatted(date: .abbreviated, time: .shortened))")
                        .fleetOverviewID("settings.general.source")
                        .fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
                } else {
                    Text(canCheckCompatibility
                        ? "No settings reading is available. Use Check compatibility from the miner page."
                        : "No settings reading is available in this offline workspace.")
                        .fleetOverviewID("settings.general.source")
                        .fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
                }
                MinerGeneralSettingsFields(statsFrequency: parsedInterval, readOnly: true) {
                    if let hostname = info?.hostname, !hostname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        FleetSensitiveValue(title: "Network hostname", value: hostname, identifier: "settings.general.hostname")
                    } else {
                        reportedValue("Network hostname", nil, id: "settings.general.hostname")
                    }
                } interval: {
                    reportedValue("Statistics interval", parsedInterval.map(MinerTuningDraft.statsFrequencyLabel),
                                  id: "settings.general.interval")
                } saveHostname: {
                    EmptyView()
                } saveInterval: {
                    EmptyView()
                }
                MinerGeneralHistoryHelp()
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
    }

    private var masthead: some View {
        HStack(alignment: .top, spacing: 12) {
            FleetOverviewGlyph(kind: .settings, tint: FleetTheme.accent, size: 27)
            VStack(alignment: .leading, spacing: 5) {
                Text("General").fleetOverviewID("settings.general.title", heading: true)
                    .fleetFont(.largeTitle, weight: .bold)
                Text(device.name).fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
                Text(store.isDemo ? "DEMO · READ ONLY" : "Read only on Windows")
                    .fleetOverviewID("settings.general.availability")
                    .fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 15, border: FleetTheme.separator, cornerRadius: 18)
    }

    private func reportedValue(_ title: String, _ value: String?, id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).fleetFont(.subheadline).foregroundColor(FleetTheme.secondary)
            let shown = value ?? MinerCapabilityPresentation.notReported
            Text(shown).desktopTextAccessibility(id: id, spokenText: "\(title), \(shown)")
                .fleetFont(.body, weight: .semibold).foregroundColor(FleetTheme.ink)
        }
    }
}
#else
#endif
