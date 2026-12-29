import Foundation
import HashFleetCore
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI

/// The same firmware settings catalog, restricted to fields reported in the saved snapshot.
struct MinerFirmwareExtrasPage: View {
    let device: MinerDevice
    let store: FleetStore

    static func reportedControls(family: String?) -> [MinerFirmwareExtra] {
        guard let family else { return [] }
        // Auxiliary firmware documents, unknown keys and action endpoints are not read here.
        return MinerFirmwareExtras.controls(for: family).filter { $0.readPath == nil && !$0.readKey.contains(".") }
    }

    static func isAvailable(device: MinerDevice, store: FleetStore) -> Bool {
        guard device.kind == .espMiner else { return false }
        let snapshot = DesktopMinerSettingsSnapshot(device: device, store: store)
        return !reportedControls(family: snapshot.info?.raw["firmwareFamily"]?.stringValue ?? device.firmwareFamily).isEmpty
    }

    var body: some View {
        let snapshot = DesktopMinerSettingsSnapshot(device: device, store: store)
        let controls = Self.reportedControls(family: snapshot.info?.raw["firmwareFamily"]?.stringValue ?? device.firmwareFamily)
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Firmware settings")
                    .desktopTextAccessibility(id: "extras.title", isHeading: true)
                    .fleetFont(.title2, weight: .bold)
                Text(device.name).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                Text(snapshot.source)
                    .desktopTextAccessibility(id: "extras.source")
                    .fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
                MinerControlsCard {
                    MinerControlsHeader(title: "Reported settings", subtitle: "Firmware changes and actions are unavailable on Windows.", symbol: "cpu")
                    ForEach(controls) { control in
                        let value = Self.reportedValue(for: control, in: snapshot.info) ?? "Not reported"
                        VStack(alignment: .leading, spacing: 4) {
                            Text(control.title).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                            Text(value).desktopTextAccessibility(id: "extras.reported.\(control.key)", spokenText: "\(control.title), \(value)")
                                .fleetFont(.body, weight: .semibold).fleetOverviewInk(FleetTheme.ink)
                        }
                    }
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
    }

    static func reportedValue(for control: MinerFirmwareExtra, in info: MinerInfo?) -> String? {
        guard control.readPath == nil, let value = info?.raw[control.readKey] else { return nil }
        let integer: Int?
        switch value {
        case .integer(let number): integer = Int(exactly: number)
        case .unsignedInteger(let number): integer = Int(exactly: number)
        case .number(let number): integer = Int(exactly: number)
        default: integer = nil
        }
        switch control.kind {
        case .toggle:
            if case .bool(let flag) = value { return flag ? "On" : "Off" }
            if integer == 0 { return "Off" }
            return integer == 1 ? "On" : nil
        case .number(let range, let unit):
            guard let integer, range.contains(integer) else { return nil }
            return "\(integer) \(unit)"
        case .choice(let options):
            return options.first { $0.value == integer }?.label
        case .textChoice(let options):
            guard case .string(let text) = value else { return nil }
            return options.first { $0.value.caseInsensitiveCompare(text) == .orderedSame }?.label
        }
    }
}
#else
import SwiftUI

/// Firmware-specific settings and actions verified in each firmware's source
/// (see `MinerFirmwareExtras`). Each write is preceded by a fresh identity check and
/// followed by a readback. Essentials applies immediately, except changes marked
/// `alwaysConfirm` (overclock, thermal shutdown limits).
struct MinerFirmwareExtrasPage: View {
    let device: MinerDevice
    @Bindable var store: FleetStore

    /// Documents keyed by read path ("" = live info).
    @State private var documents: [String: [String: JSONValue]] = [:]
    @State private var drafts: [String: Int] = [:]
    @State private var pending: Pending?
    @State private var confirmedChange: Pending?
    @State private var isSending = false
    @State private var message: String?
    @State private var failure: String?
    @Environment(\.dynamicTypeSize) private var textSize

    #if DEBUG
    init(device: MinerDevice, store: FleetStore) {
        self.device = device
        self.store = store
    }

    /// Seeds documents the page would otherwise fetch, so tests render the editors with reported values.
    init(device: MinerDevice, store: FleetStore, documents: [String: [String: JSONValue]],
         message: String? = nil, failure: String? = nil) {
        self.device = device
        self.store = store
        _documents = State(initialValue: documents)
        _message = State(initialValue: message)
        _failure = State(initialValue: failure)
    }
    #endif

    struct Pending: Identifiable {
        let id = UUID()
        let control: MinerFirmwareExtra?
        let action: MinerFirmwareAction?
        let value: Int
        let title: String
        var detail: String {
            switch (control?.key, value) {
            case ("overclockEnabled", 0):
                "Turns off the firmware option that allows settings above stock frequency and voltage limits."
            case ("useNTP", 0):
                "The miner will stop syncing its clock with an NTP server."
            default:
                control?.detail ?? action?.detail ?? ""
            }
        }
        var risky: Bool { control?.alwaysConfirm == true }
    }

    private var info: MinerInfo? { store.snapshot(for: device.id)?.info }
    private var family: String {
        (device.firmwareFamily ?? info?.raw["firmwareFamily"]?.stringValue ?? "bitaxe").lowercased()
    }
    private var controls: [MinerFirmwareExtra] { MinerFirmwareExtras.controls(for: family) }
    private var actions: [MinerFirmwareAction] {
        MinerFirmwareExtras.actions(for: family).filter { $0.isVisible(in: info?.raw ?? [:]) }
    }
    private var essentials: Bool { store.preferences.dashboardMode == .essentials }
    private var usesColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }

    private func document(for control: MinerFirmwareExtra) -> [String: JSONValue] {
        control.readPath.map { documents[$0] ?? [:] } ?? (info?.raw ?? [:])
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            pageContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { pageContent }
                .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(FleetTheme.canvas)
        .navigationTitle("Firmware")
        .navigationBarTitleDisplayMode(.inline)
        .tint(FleetTheme.accent)
        .fleetPerformanceScreen("Firmware settings")
        .task { await loadDocuments() }
        .refreshable { await loadDocuments() }
        .sheet(item: $pending, onDismiss: sendConfirmedChange) { change in
            let reported = change.control.flatMap { $0.currentValue(in: document(for: $0)) }
            MinerFirmwareChangeReview(device: device, change: change, reported: reported) {
                confirmedChange = change
            }
        }
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            masthead
            feedback
            if controls.isEmpty && actions.isEmpty {
                MinerControlsCard {
                    Label("This firmware reports no additional settings.", systemImage: "cpu")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            controlsGrid
            actionsGrid
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var masthead: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Firmware settings")
                    .fleetFont(.title2, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("extras.title")
                Text(device.name)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityIdentifier("extras.miner")
                if let version = info?.raw["version"]?.stringValue, !version.isEmpty {
                    Text(version)
                        .fleetFont(.footnote, design: .monospaced)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityIdentifier("extras.version")
                }
                Text(modeDetail)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("extras.modeDetail")
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !textSize.isAccessibilitySize {
                Image(systemName: "cpu")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 52, height: 52)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var modeDetail: String {
        if store.isDemo { return "Demo firmware settings are read only." }
        return essentials ? "Standard changes apply immediately. Hardware limits require confirmation."
            : "Review each change before sending it to the miner."
    }

    @ViewBuilder private var feedback: some View {
        if isSending {
            ProgressView("Applying firmware change…")
                .fleetFont(.footnote)
        }
        if let message {
            Label(message, systemImage: "checkmark.circle.fill")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.positive)
                .accessibilityIdentifier("extras.result")
        }
        if let failure {
            Label(failure, systemImage: "exclamationmark.triangle.fill")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.warning)
                .accessibilityIdentifier("extras.error")
        }
        if let title = info?.raw["fault_notice_title"]?.stringValue, actions.contains(where: { $0.id == "faultAck" }) {
            Label("\(title): \(info?.raw["fault_notice_reason"]?.stringValue ?? "")",
                  systemImage: "exclamationmark.octagon.fill")
                .fleetFont(.footnote, weight: .semibold)
                .foregroundStyle(FleetTheme.warning)
        }
    }

    @ViewBuilder private var controlsGrid: some View {
        if !controls.isEmpty {
            FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 295, spacing: 14) {
                ForEach(controls) { control in
                    MinerControlsCard(fillsHeight: usesColumns) {
                        VStack(alignment: .leading, spacing: 6) {
                            MinerControlsHeader(title: control.title, subtitle: control.detail, symbol: symbol(control.key))
                            if essentials && control.alwaysConfirm && !store.isDemo {
                                Label("Requires confirmation", systemImage: "checkmark.shield")
                                    .fleetFont(.caption, weight: .medium)
                                    .foregroundStyle(FleetTheme.secondary)
                            }
                        }
                        .frame(maxHeight: usesColumns ? .infinity : nil, alignment: .topLeading)
                        Divider().accessibilityHidden(true)
                        editor(control)
                    }
                    .accessibilityElement(children: .contain)
                }
            }
            .disabled(isSending || confirmedChange != nil || store.isDemo)
        }
    }

    @ViewBuilder private var actionsGrid: some View {
        if !actions.isEmpty {
            Text("Firmware actions")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
            FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 295, spacing: 14) {
                ForEach(actions) { action in
                    MinerControlsCard(fillsHeight: usesColumns) {
                        MinerControlsHeader(title: action.title, subtitle: action.detail, symbol: symbol(action.id))
                        Button(action.title) {
                            request(Pending(control: nil, action: action, value: 0, title: "\(action.title)?"))
                        }
                        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                        .accessibilityIdentifier("extras.action.\(action.id)")
                    }
                    .accessibilityElement(children: .contain)
                }
            }
            .disabled(isSending || confirmedChange != nil || store.isDemo)
        }
    }

    @ViewBuilder
    private func editor(_ control: MinerFirmwareExtra) -> some View {
        let reported = document(for: control)
        let current = control.currentValue(in: reported)
        if !control.companionKeys.isEmpty,
           current == nil || control.companionKeys.contains(where: { reported[$0] == nil || reported[$0] == .null }) {
            Label {
                Text(readOnlyValue(control, current: current))
                    .accessibilityIdentifier("extras.\(control.key).readOnly")
            } icon: {
                Image(systemName: "lock")
                    .accessibilityHidden(true)
            }
            .fleetFont(.subheadline)
            .foregroundStyle(FleetTheme.secondary)
            .frame(minHeight: 44)
        } else {
            editableControl(control, current: current)
        }
    }

    private func readOnlyValue(_ control: MinerFirmwareExtra, current: Int?) -> String {
        guard let current else { return "Not reported" }
        switch control.kind {
        case .number(_, let unit):
            return "Reported: \(current) \(unit)"
        case .textChoice(let options):
            return options[current].label
        default:
            return "Not reported"
        }
    }

    @ViewBuilder
    private func editableControl(_ control: MinerFirmwareExtra, current: Int?) -> some View {
        switch control.kind {
        case .toggle:
            Toggle(isOn: Binding(
                get: { (current ?? 0) == 1 },
                set: { on in
                    FleetHaptics.light()
                    let title = control.key == "overclockEnabled"
                        ? (on ? "Enable overclocking?" : "Disable overclocking?")
                        : "\(on ? "Turn on" : "Turn off") \(control.title.lowercased())?"
                    request(Pending(control: control, action: nil, value: on ? 1 : 0,
                                    title: title))
                }
            )) {
                Text(current == nil ? "Not reported" : ((current ?? 0) == 1 ? "On" : "Off"))
                    .fleetFont(.subheadline, weight: .semibold)
            }
            .toggleStyle(.switch)
            .frame(minHeight: 44)
            .accessibilityLabel(control.title)
            .accessibilityIdentifier("extras.\(control.key)")
        case .choice(let options):
            choicePicker(control, current: current, options: options.map { ($0.value, $0.label) })
        case .textChoice(let options):
            choicePicker(control, current: current, options: options.enumerated().map { ($0.offset, $0.element.label) })
        case .number(let range, let unit):
            let draft = drafts[control.key] ?? current ?? range.lowerBound
            let layout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 12))
            layout {
                Stepper(value: Binding(get: { draft }, set: {
                    FleetHaptics.light()
                    drafts[control.key] = $0
                }),
                        in: range, step: unit == "W" ? 5 : 1) {
                    Text("\(draft) \(unit)").fleetFont(.subheadline, design: .monospaced)
                }
                .accessibilityIdentifier("extras.\(control.key)")
                Button("Apply") {
                    request(Pending(control: control, action: nil, value: draft,
                                    title: "Set \(control.title.lowercased()) to \(draft) \(unit)?"))
                }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact))
                .disabled(draft == current)
                .accessibilityIdentifier("extras.\(control.key).apply")
            }
            Text(current.map { "Reported: \($0) \(unit)" } ?? "Not reported")
                .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
        }
    }

    private func choicePicker(_ control: MinerFirmwareExtra, current: Int?, options: [(Int, String)]) -> some View {
        Picker(control.title, selection: Binding(
            get: { current ?? -1 },
            set: { value in
                guard value != current, let label = options.first(where: { $0.0 == value })?.1 else { return }
                FleetHaptics.light()
                request(Pending(control: control, action: nil, value: value,
                                title: "Set \(control.title.lowercased()) to \(label)?"))
            }
        )) {
            if current == nil { Text("Not reported").tag(-1) }
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("extras.\(control.key)")
    }

    private func symbol(_ key: String) -> String {
        switch key {
        case "overclockEnabled", "overclock": "bolt.fill"
        case "useNTP": "clock"
        case "pidTargetTemp", "overheat_temp", "asic_fan_c", "asic_shutdown_c", "vr_fan_c", "vr_shutdown_c", "unit":
            "thermometer.medium"
        case "flipscreen", "autoscreenoff", "mode": "display"
        case "pcap", "rating_w": "powerplug"
        case "enabled": "chart.bar"
        case "faultAck": "exclamationmark.octagon"
        case "updateCheck": "arrow.down.circle"
        case "retune": "arrow.triangle.2.circlepath"
        default: "dial.medium"
        }
    }

    private func request(_ change: Pending) {
        guard !isSending, pending == nil, confirmedChange == nil else { return }
        if essentials && !change.risky {
            send(change)
        } else {
            pending = change
        }
    }

    private func sendConfirmedChange() {
        guard let change = confirmedChange else { return }
        send(change)
        confirmedChange = nil
    }

    private var canWrite: Bool {
        !store.isDemo && MinerWriteAvailability.allows(
            store.snapshot(for: device.id), device: device, currentDevices: store.visibleDevices, isDemo: store.isDemo
        )
    }

    private func loadDocuments() async {
        guard !store.isDemo else { return }
        let adapter = MinerFirmwareAdapter(device: device, session: store.session)
        var seen = Set<String>()
        for control in controls {
            guard let path = control.readPath, seen.insert(path).inserted else { continue }
            if let doc = try? await adapter.readExtraDocument(control) { documents[path] = doc }
        }
    }

    private func send(_ change: Pending) {
        message = nil
        failure = nil
        guard canWrite, let identity = info.flatMap(MinerInlineActionState.identity(from:)) else {
            failure = "Miner offline or stale. Refresh first. Nothing was sent."
            return
        }
        isSending = true
        Task { @MainActor in
            defer { isSending = false }
            let adapter = MinerFirmwareAdapter(device: device, session: store.session)
            do {
                // Fresh identity check right before the write.
                let fresh = try await adapter.info()
                guard MinerInlineActionState.identity(from: fresh) == identity else {
                    failure = "The miner identity changed. Nothing was sent."
                    return
                }
                if let action = change.action {
                    try await adapter.runFirmwareAction(action, live: fresh.raw)
                    _ = await store.refreshAfterWrite(for: device)
                    message = "\(action.title) · sent"
                    return
                }
                guard let control = change.control else { return }
                let doc = control.readPath == nil ? fresh.raw : try await adapter.readExtraDocument(control)
                guard let payload = control.payload(change.value, document: doc) else {
                    failure = "That value is out of range or conflicts with another limit. Nothing was sent."
                    return
                }
                try await adapter.writeExtra(control, payload: payload)
                _ = await store.refreshAfterWrite(for: device)
                await loadDocuments()
                drafts[control.key] = nil
                let readBack = control.currentValue(in: document(for: control))
                message = readBack == change.value
                    ? "\(control.title) set and confirmed"
                    : "\(control.title) sent · readback \(readBack.map(String.init) ?? "not reported")"
            } catch {
                failure = "Not applied: \(error.localizedDescription)"
            }
        }
    }
}

private struct MinerFirmwareChangeReview: View {
    let device: MinerDevice
    let change: MinerFirmwareExtrasPage.Pending
    let reported: Int?
    let onApply: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    private var pairedLayout: AnyLayout {
        textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            pageContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { pageContent }
                .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 530, height: 385, startsCompactOnPhone: true, compactPhoneHeight: 460)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("extras.review")
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerToolMasthead(title: change.title, deviceName: device.name,
                              symbol: change.risky ? "exclamationmark.shield" : "cpu",
                              identifier: "extras.review.title")
            details
            actions
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(device.address, systemImage: "cpu")
                .fleetFont(.caption, design: .monospaced)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityIdentifier("extras.review.address")
            if let control = change.control {
                pairedLayout {
                    valueTile("Reported", value: valueLabel(reported, kind: control.kind), proposed: false)
                    valueTile("Proposed", value: valueLabel(change.value, kind: control.kind), proposed: true)
                }
            } else if let action = change.action {
                Text("\(action.method) \(action.path)")
                    .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("extras.review.request")
            }
            Text(change.detail)
                .fleetFont(.subheadline)
                .foregroundStyle(change.risky ? FleetTheme.warning : FleetTheme.secondary)
                .accessibilityIdentifier("extras.review.detail")
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
    }

    private func valueTile(_ title: String, value: String, proposed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).fleetFont(.caption, weight: .medium).foregroundStyle(FleetTheme.secondary)
            Text(value)
                .fleetFont(.headline)
                .foregroundStyle(proposed ? FleetTheme.accent : FleetTheme.ink)
                .accessibilityIdentifier(proposed ? "extras.review.proposed" : "extras.review.reported")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(10)
        .background(proposed ? FleetTheme.accent.opacity(0.09) : FleetTheme.raised, in: RoundedRectangle(cornerRadius: 10))
    }

    private func valueLabel(_ value: Int?, kind: MinerFirmwareExtra.Kind) -> String {
        guard let value else { return "Not reported" }
        switch kind {
        case .toggle: return value == 1 ? "On" : "Off"
        case .number(_, let unit): return "\(value) \(unit)"
        case .choice(let options): return options.first { $0.value == value }?.label ?? String(value)
        case .textChoice(let options): return options.indices.contains(value) ? options[value].label : "Not reported"
        }
    }

    private var actions: some View {
        pairedLayout {
            Button("Cancel", role: .cancel) { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("extras.review.cancel")
            Button("Apply change", role: change.risky ? .destructive : nil) {
                onApply()
                dismiss()
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .accessibilityIdentifier("extras.review.apply")
        }
    }
}
#endif
