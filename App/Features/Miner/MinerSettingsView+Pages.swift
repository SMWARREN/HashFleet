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

private enum MinerDisplayField: String, CaseIterable, Identifiable {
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
private struct MinerDisplaySettingsFields<Fields: View, Save: View>: View {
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
private struct MinerGeneralSettingsFields<Hostname: View, Interval: View, NameAction: View, IntervalAction: View>: View {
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
        DesktopAdaptiveGrid(Field.allCases, minimumWidth: 340, columnSpacing: 14, rowSpacing: 14, maximumColumns: 2) {
            field in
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

    private func card<Content: View, Action: View>(_ title: String, subtitle: String, symbol: String,
        @ViewBuilder content: () -> Content, @ViewBuilder action: () -> Action) -> some View {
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

private struct MinerGeneralHistoryHelp: View {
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
extension MinerSettingsView {
    /// The pushed editor owns its draft and save alerts on both settings hub routes.
    var generalSettingsDestination: some View {
        MinerSettingsView(device: device, store: store, insights: insights, initialCategory: .general)
    }

    var generalPage: some View {
        settingsEditorPage("General") {
            settingsMasthead(
                "General",
                symbol: "gearshape",
                titleID: "settings.general.title",
                editingNote: "Save applies each edit to this miner."
            )
        } content: {
            MinerGeneralSettingsFields(statsFrequency: statsFrequency) {
                generalHostnameField
            } interval: {
                generalIntervalField
            } saveHostname: {
                generalSaveButton("Save name", id: "settings.general.saveHostname", hasEdits: hostname != (info?.hostname ?? "")) {
                    guard !hostname.isEmpty, hostname.range(of: "^[a-zA-Z0-9-]+$", options: .regularExpression) != nil else {
                        error = "Hostname may contain only letters, digits and hyphens."
                        return
                    }
                    submit(.settings, object: ["hostname": hostname])
                }
            } saveInterval: {
                let intervalChanges = statsFrequency != nil && statsFrequency.map(Double.init) != info?.raw["statsFrequency"]?.doubleValue
                generalSaveButton("Save interval", id: "settings.general.saveInterval", hasEdits: intervalChanges) {
                    do { submit(.settings, json: try MinerTuningDraft.statsFrequencyPayload(statsFrequency)) } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
        } footer: {
            MinerGeneralHistoryHelp()
        }
    }

    private var generalHostnameField: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldLabel("Network hostname")
                .accessibilityHidden(true)
            settingsInputSurface(
                TextField("Network hostname", text: $hostname)
                    .textFieldStyle(.plain)
                    .fleetFont(.body, design: .monospaced)
                    .foregroundStyle(FleetTheme.ink)
                    .focused(editingFocus, equals: .hostname)
                    .submitLabel(.done)
                    .onSubmit { editingFocus.wrappedValue = nil }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("settings.general.hostname"),
                focused: editingFocus.wrappedValue == .hostname
            )
            .id(EditingField.hostname)
            Text("Use letters, numbers and hyphens.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
            fieldNote("hostname", label: "the device name")
        }
    }

    private var generalIntervalField: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                fieldLabel("Statistics interval").accessibilityHidden(true)
                generalIntervalPicker
            }
            fieldNote("statsFrequency", label: "the statistics interval")
        }
    }

    private var generalIntervalPicker: some View {
        let selected = statsFrequency.map(MinerTuningDraft.statsFrequencyLabel) ?? "Choose an interval"
        return Menu {
            Picker("Statistics interval", selection: $statsFrequency) {
                Text("Choose an interval").tag(Optional<Int>.none)
                ForEach(MinerTuningDraft.statsFrequencyOptions(reported: reportedFields?["statsFrequency"]), id: \.self) { seconds in
                    Text(MinerTuningDraft.statsFrequencyLabel(seconds)).tag(Optional(seconds))
                }
            }
        } label: {
            settingsInputSurface(
                HStack(spacing: 8) {
                    Text(selected).fleetFont(.body, weight: .semibold)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.up.chevron.down")
                        .fleetFont(.caption, weight: .semibold)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(FleetTheme.accent)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fleetDesignedMenu()
        .onChange(of: statsFrequency) { FleetHaptics.selection() }
        .accessibilityLabel("Statistics interval")
        .accessibilityValue(selected)
        .accessibilityIdentifier("settings.general.interval")
    }

    func settingsInputSurface<Content: View>(_ field: Content, focused: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        return field
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(FleetTheme.canvas, in: shape)
            .overlay {
                shape.strokeBorder(focused ? FleetTheme.accent : FleetTheme.separator)
                    .allowsHitTesting(false)
            }
    }

    private func generalSaveButton(_ title: String, id: String, hasEdits: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(FleetPrimaryButtonStyle(tone: hasEdits ? .accent : .secondary, size: .compact, fullWidth: true))
            .disabled(isSaving)
            .accessibilityIdentifier(id)
    }

    var coolingPage: AnyView {
        if usesCoolingPreview {
            if NumberFirstPreview.usesLivePhoneLayouts && !store.isDemo {
                let destination = MinerCoolingPreview.LiveDestination(
                    target: "\(device.name) (\(device.address))", save: saveLiveCooling
                )
                return AnyView(MinerCoolingPreview(
                    mode: store.preferences.dashboardMode, info: info, canEdit: canWriteLiveCooling,
                    minerName: device.name, live: destination
                ).id(device))
            }
            let canEdit = info.map { NumberFirstPreview.minerAvailability($0).cooling } == true
            return AnyView(MinerCoolingPreview(
                mode: store.preferences.dashboardMode, info: info, canEdit: canEdit, minerName: device.name
            ))
        }
        return AnyView(reviewedCoolingPage)
    }

    private var canWriteLiveCooling: Bool {
        guard NumberFirstPreview.usesLivePhoneLayouts, usesCoolingPreview, !store.isDemo,
              device.kind != .xmrig, store.visibleDevices.contains(where: {
                  $0.id == device.id && $0.address == device.address && $0.kind == device.kind
              }), let info, NumberFirstPreview.minerAvailability(info, device: device, store: store).cooling
        else { return false }
        return MinerWriteAvailability.allows(
            store.snapshot(for: device.id), device: device, currentDevices: store.visibleDevices, isDemo: store.isDemo
        )
    }

    private func saveLiveCooling(
        from baseline: MinerCoolingPreviewDraft, to requested: MinerCoolingPreviewDraft
    ) async throws -> MinerCoolingPreviewDraft {
        guard canWriteLiveCooling, MinerCoolingPreviewDraft(info: info) == baseline,
              let identity = info.flatMap(MinerInlineActionState.identity(from:)) else {
            throw MinerToolError.message("Cooling access or settings changed. Refresh before applying. No request was sent.")
        }
        let changes = try requested.liveChanges(from: baseline)
        guard !changes.isEmpty else { throw MinerToolError.message("No cooling changes to apply.") }
        let operation = MinerOperationModel(session: store.session)
        await operation.execute(
            device: device, endpoint: .settings, body: try JSONEncoder().encode(JSONValue.object(changes)),
            query: [], isDemo: store.isDemo,
            validatePreflight: { fresh in
                guard MinerInlineActionState.identity(from: fresh) == identity,
                      MinerCoolingPreviewDraft(info: fresh) == baseline else {
                    throw MinerToolError.message("Cooling settings changed on the miner. Refresh and review again. No write was sent.")
                }
            },
            writeAuthorized: {
                canWriteLiveCooling && MinerCoolingPreviewDraft(info: info) == baseline
                    && info.flatMap(MinerInlineActionState.identity(from:)) == identity
            }
        )
        if let error = operation.error { throw MinerToolError.message("Cooling change not verified: \(error)") }
        guard await store.refreshAfterWrite(for: device), let refreshed = info else {
            throw MinerToolError.message("Request accepted, but a fresh reading was unavailable. Refresh before trying again.")
        }
        // Avalon reports no fan mode or setpoint to read back (only the live FanR duty), so the
        // accepted cgminer reply is the confirmation and the chosen mode stays selected.
        if !requested.reportsMode { return requested }
        let readback = MinerCoolingPreviewDraft(info: refreshed)
        guard readback.automatic == requested.automatic,
              requested.activeFields.allSatisfy({ readback[$0] == requested[$0] }) else {
            throw MinerToolError.message("Request accepted, but the miner did not report the requested cooling settings. Check the miner before trying again.")
        }
        return readback
    }

    private var reviewedCoolingPage: some View {
        settingsEditorPage("Cooling") {
            MinerCoolingOverview(
                info: info, minerName: device.name, isDemo: store.isDemo, isCurrent: !offlineReadOnly,
                animatesArtwork: true
            )
        } content: {
            settingsHubCard {
                settingsHubHeader("Fan control", subtitle: "Automatic fan, speed and temperature.", symbol: "fan")
                Divider().overlay(FleetTheme.separator)
                HStack {
                    Text("Automatic fan control").foregroundStyle(FleetTheme.ink)
                    Spacer()
                    Toggle("Automatic fan control", isOn: $autoFan).labelsHidden().tint(FleetTheme.positive)
                        .onChange(of: autoFan) { FleetHaptics.light() }
                }
                .fleetFont(.subheadline)
                .padding(.vertical, 7)
                .overlay(alignment: .bottom) { Divider().overlay(FleetTheme.separator) }
                fieldNote("autofanspeed", label: "automatic fan control")

                if autoFan {
                    HStack {
                        Text("Temperature target").foregroundStyle(FleetTheme.ink)
                        Spacer()
                        TextField("Temperature target (°C)", text: $temperatureTarget)
                            .focused(editingFocus, equals: .temperature)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numberPad)
                            .frame(width: regularNumericFieldWidth)
                            .id(EditingField.temperature)
                        Text("°C").foregroundStyle(FleetTheme.secondary)
                    }
                    .fleetFont(.subheadline)
                    .padding(.vertical, 7)
                    fieldNote("temptarget", label: "the temperature target")
                } else {
                    HStack {
                        Text("Manual fan speed").foregroundStyle(FleetTheme.ink)
                        Spacer()
                        TextField("Manual fan speed (%)", text: $fanSpeed)
                            .focused(editingFocus, equals: .fanSpeed)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numberPad)
                            .frame(width: compactNumericFieldWidth)
                            .id(EditingField.fanSpeed)
                        Text("%").foregroundStyle(FleetTheme.secondary)
                    }
                    .fleetFont(.subheadline)
                    .padding(.vertical, 7)
                    fieldNote("manualFanSpeed", label: "the manual fan speed")
                }

                Text(
                    ("Current audited firmware accepts a 35–66 °C target and 0–100% manual fan input. "
                    + "These are API constraints, not a safety recommendation. Older firmware differs. "
                        + "Low fan speed or a high target can cause overheating. "
                            + "Existing thermal protection settings are left untouched.")
                )
                .fleetFont(.caption).foregroundStyle(FleetTheme.warning)
                proposalReviewButton("Review cooling change") {
                    do {
                        show(
                            .settings,
                            json: try MinerTuningDraft.coolingPayload(
                                automatic: autoFan,
                                manualSpeed: fanSpeed,
                                target: temperatureTarget
                            )
                        )
                    } catch { self.error = error.localizedDescription }
                }
                Text("Review and confirm before sending to your miner.")
                    .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .fleetStaggeredEntrance(index: 1, reduceMotion: reduceMotion)

            if autoFan {
                settingsHubCard {
                    settingsHubHeader(
                        "Minimum fan speed",
                        subtitle: "Lowest speed automatic control may request.",
                        symbol: "wind"
                    )
                    Divider().overlay(FleetTheme.separator)
                    HStack {
                        Text("Minimum fan speed").foregroundStyle(FleetTheme.ink)
                        Spacer()
                        TextField("Minimum fan speed (%)", text: $minFanSpeed)
                            .focused(editingFocus, equals: .minFanSpeed)
                            .id(EditingField.minFanSpeed)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.numberPad)
                            .frame(width: compactNumericFieldWidth)
                        Text("%").foregroundStyle(FleetTheme.secondary)
                    }
                    .fleetFont(.subheadline)
                    .padding(.vertical, 7)
                    fieldNote("minFanSpeed", label: "the minimum fan speed")
                    Text(
                        ("Automatic control only. Audited firmware accepts 0–99% and uses this as the lowest speed "
                        + "its temperature controller may request while automatic control is on. "
                            + "Overheat, paused, no-pool and startup states use their own fixed speeds instead. "
                            + "0 permits a fully stopped fan. "
                                + "This is a firmware input bound, not a safe airflow recommendation for your board.")
                    )
                    .fleetFont(.caption).foregroundStyle(FleetTheme.warning)
                    proposalReviewButton("Review minimum fan speed") {
                        do { show(.settings, json: try MinerTuningDraft.minimumFanSpeedPayload(minFanSpeed)) } catch {
                            self.error = error.localizedDescription
                        }
                    }
                }
                .fleetStaggeredEntrance(index: 2, reduceMotion: reduceMotion)
            }
        }
    }

    /// The pushed editor owns its draft and save alerts on both settings hub routes.
    var displaySettingsDestination: some View {
        MinerSettingsView(device: device, store: store, insights: insights, initialCategory: .display)
    }

    var displayPage: some View {
        settingsEditorPage("Display", showsSaveFeedback: !showsDisplayFeedbackByButton) {
            settingsMasthead(
                "Display",
                titleID: "settings.display.title",
                editingNote: "Display changes take effect after a miner restart."
            ) {
                displayPreview
            }
        } content: {
            MinerDisplaySettingsFields(readOnly: false) { field in
                switch field {
                case .rotation:
                    displayRotationPicker
                    fieldNote("rotation", label: "screen rotation")
                case .inversion:
                    displayColorsField
                case .timeout:
                    displayTimeoutField
                }
            } save: { field in
                switch field {
                case .rotation:
                    displaySaveButton("Save rotation", setting: .rotation) {
                        try MinerTuningDraft.rotationPayload(screenRotation)
                    }
                case .inversion:
                    displaySaveButton("Save screen colors", setting: .colors) {
                        MinerTuningDraft.inversionPayload(screenInverted)
                    }
                case .timeout:
                    displaySaveButton("Save display timeout", setting: .timeout) {
                        try MinerTuningDraft.displayTimeoutPayload(displayTimeout)
                    }
                }
            }
        }
    }

    private var displayPreview: some View {
        let pixels: Color = screenInverted ? .black : .white
        let background: Color = screenInverted ? .white : .black
        return VStack(spacing: 2) {
            VStack(alignment: .leading, spacing: 4) {
                RoundedRectangle(cornerRadius: 1.5).frame(width: 22, height: 3)
                RoundedRectangle(cornerRadius: 1.5).frame(width: 34, height: 3)
                RoundedRectangle(cornerRadius: 1.5).frame(width: 15, height: 3)
            }
            .foregroundStyle(pixels)
            .frame(width: 61, height: 35)
            .background(background, in: RoundedRectangle(cornerRadius: 5))
            .padding(4)
            .background(FleetTheme.charcoal, in: RoundedRectangle(cornerRadius: 9))
            .overlay {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(FleetTheme.accent.opacity(0.48))
            }
            .rotationEffect(.degrees(Double(screenRotation ?? 0)))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: screenRotation)
            .frame(width: 82, height: 72)
            Text("Preview")
                .fleetFont(.caption2, weight: .medium)
                .foregroundStyle(FleetTheme.secondary)
        }
        .accessibilityHidden(true)
    }

    private var displayRotationPicker: some View {
        let selected = screenRotation.map { "\($0)°" } ?? "Choose rotation"
        return Menu {
            Picker("Screen rotation", selection: $screenRotation) {
                Text("Choose rotation").tag(Optional<Int>.none)
                ForEach(MinerTuningDraft.displayAngles, id: \.self) { angle in
                    Text("\(angle)°").tag(Optional(angle))
                }
            }
        } label: {
            settingsInputSurface(
                HStack(spacing: 8) {
                    Text(selected).fleetFont(.body, weight: .semibold)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.up.chevron.down")
                        .fleetFont(.caption, weight: .semibold)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(FleetTheme.accent)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fleetDesignedMenu()
        .disabled(isSaving || isRestartingDisplay)
        .onChange(of: screenRotation) { FleetHaptics.selection() }
        .accessibilityLabel("Screen rotation")
        .accessibilityValue(selected)
        .accessibilityIdentifier("settings.display.rotation")
    }

    @ViewBuilder private var displayColorsField: some View {
        settingsInputSurface(
            Toggle("Invert screen colors", isOn: $screenInverted)
                .toggleStyle(.switch)
                .fleetFont(.subheadline)
                .tint(FleetTheme.accent)
                .disabled(isSaving || isRestartingDisplay)
                .accessibilityIdentifier("settings.display.inversion")
                .onChange(of: screenInverted) { FleetHaptics.light() }
        )
        fieldNote("invertscreen", label: "inverted screen colors")
    }

    @ViewBuilder private var displayTimeoutField: some View {
        settingsInputSurface(
            HStack(spacing: 8) {
                TextField("Display timeout (minutes)", text: $displayTimeout)
                    .textFieldStyle(.plain)
                    .fleetFont(.body, weight: .semibold, design: .monospaced)
                    .foregroundStyle(FleetTheme.ink)
                    .focused(editingFocus, equals: .displayTimeout)
                    .submitLabel(.done)
                    .onSubmit { editingFocus.wrappedValue = nil }
                    .accessibilityIdentifier("settings.display.timeout")
                    .keyboardType(.numbersAndPunctuation)
                    .disabled(isSaving || isRestartingDisplay)
                Text("min")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
            },
            focused: editingFocus.wrappedValue == .displayTimeout
        )
        .id(EditingField.displayTimeout)
        Text("−1 keeps the display on. 0 turns it off.")
            .fleetFont(.caption)
            .foregroundStyle(FleetTheme.secondary)
        fieldNote("displayTimeout", label: "the display timeout")
    }
}
#endif
