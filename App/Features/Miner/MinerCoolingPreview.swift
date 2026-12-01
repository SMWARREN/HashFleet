import SwiftUI
import HashFleetCore
#if os(iOS)
import UIKit
#endif

/// Validated configuration, not sensor data. A missing field never becomes an editable default.
struct MinerCoolingPreviewDraft: Equatable {
    enum Field: String {
        case target = "temptarget"
        case manual = "manualFanSpeed"
        case minimum = "minFanSpeed"

        var bounds: ClosedRange<Int> {
            switch self {
            case .target: MinerTuningDraft.coolingTargetBounds
            case .manual: MinerTuningDraft.manualFanSpeedBounds
            case .minimum: MinerTuningDraft.minimumFanSpeedBounds
            }
        }

        var title: String {
            switch self {
            case .target: "Temperature target"
            case .manual: "Manual fan speed"
            case .minimum: "Minimum fan speed"
            }
        }

        var suffix: String { self == .target ? "°C" : "%" }
        var spokenUnit: String { self == .target ? "degrees Celsius" : "percent" }
    }

    private(set) var automatic: Bool?
    private var values: [Field: Int] = [:]
    /// False when the firmware does not report its fan mode (Canaan Avalon: `FanR` is the live duty
    /// and `fan-spd,-1` selects automatic, Avalon_Nano3s driver-avalon.c:1940). The user then picks
    /// a mode explicitly and the manual speed is only a starting point, not a configured value.
    private(set) var reportsMode = true
    /// Lowest manual duty the firmware accepts (Avalon `fan-spd` 15-100).
    private(set) var manualMinimum = 0
    /// Wire value for automatic mode. NerdQAxe / BS-1 PID (the mode that follows the target) is 2.
    private(set) var automaticValue: Int64 = 1
    /// False for firmware that supports automatic fan mode without a temperature target.
    private(set) var requiresAutoTarget = true

    init(info: MinerInfo?) {
        let raw = info?.raw ?? [:]
        let family = (raw["firmwareFamily"]?.stringValue ?? "").lowercased()
        manualMinimum = MinerDriverCapabilities.forFamily(family.isEmpty ? nil : family, info: info).fanMinPct
        if ["nerdqaxe", "nerdoctaxe", "bitfortun"].contains(family) { automaticValue = 2 }
        if family == "thoros" || family == "nmaxe" { requiresAutoTarget = false }
        if family == "canaan" {
            reportsMode = false
            if let duty = raw["fanspeed"]?.doubleValue, duty.isFinite {
                values[.manual] = min(100, max(manualMinimum, Int(duty.rounded())))
            }
            return
        }
        automatic = Self.automaticMode(raw["autofanspeed"])
        let reported: [Field: JSONValue] = [
            // NerdQAxe / Bitfortun BS-1 name the PID target `pidTargetTemp` and report -1 without PID.
            .target: raw["temptarget"] ?? raw["pidTargetTemp"],
            .manual: raw["manualFanSpeed"],
            .minimum: raw["minFanSpeed"]
        ].compactMapValues { $0 }
        for (field, value) in reported {
            if let number = value.doubleValue, let value = Int(exactly: number), field.bounds.contains(value) {
                values[field] = value
            }
        }
    }

    /// AxeOS sends 0/1 or a bool. NerdQAxe and BS-1 use 0 manual, 1 classic curve, 2 PID
    /// (nvs_config.h CONFIG_AUTO_FAN_SPEED_VALUE), so any non-zero mode is automatic.
    static func automaticMode(_ value: JSONValue?) -> Bool? {
        if let flag = value?.boolValue { return flag }
        guard let number = value?.doubleValue, number.isFinite, number >= 0 else { return nil }
        return number != 0
    }

    /// The miner reports enough to show at least one usable fan mode.
    var hasControls: Bool {
        supportsMode(automatic: true) || supportsMode(automatic: false)
    }

    subscript(field: Field) -> Int? { values[field] }

    static func == (lhs: Self, rhs: Self) -> Bool {
        guard lhs.reportsMode == rhs.reportsMode, lhs.automatic == rhs.automatic else { return false }
        if lhs.reportsMode { return lhs.values == rhs.values }
        // Live duty is used to seed a choice. Only its availability changes which modes are usable.
        return lhs.supportsMode(automatic: false) == rhs.supportsMode(automatic: false)
    }

    var activeFields: [Field] {
        switch automatic {
        case true?: reportsMode ? [.target, .minimum] : []
        case false?: [.manual]
        case nil: []
        }
    }

    func supportsMode(automatic: Bool) -> Bool {
        if !reportsMode { return automatic || self[.manual] != nil }
        guard self.automatic != nil else { return false }
        if automatic { return !requiresAutoTarget || self[.target] != nil }
        return self[.manual] != nil
    }

    mutating func select(automatic: Bool) {
        if supportsMode(automatic: automatic) { self.automatic = automatic }
    }

    func adjusted(_ field: Field, increasing: Bool) -> Int? {
        guard activeFields.contains(field), let current = self[field] else { return nil }
        let next = current + (increasing ? 1 : -1)
        let lower = field == .manual ? max(field.bounds.lowerBound, manualMinimum) : field.bounds.lowerBound
        return (lower...field.bounds.upperBound).contains(next) ? next : nil
    }

    mutating func adjust(_ field: Field, increasing: Bool) {
        if let next = adjusted(field, increasing: increasing) { values[field] = next }
    }

    /// Copy only changed, active settings. A mode switch includes its reported active setpoint.
    func changes(from applied: Self) -> [String: JSONValue] {
        guard let automatic, supportsMode(automatic: automatic) else { return [:] }
        var changes: [String: JSONValue] = [:]
        let modeChanged = automatic != applied.automatic
        if modeChanged { changes["autofanspeed"] = .integer(automatic ? automaticValue : 0) }
        for field in activeFields {
            if let value = self[field], value != applied[field] || (modeChanged && field != .minimum) {
                changes[field.rawValue] = .integer(Int64(value))
            }
        }
        return changes
    }

    func applying(_ changes: [String: JSONValue]) -> Self {
        var applied = self
        if let mode = changes["autofanspeed"]?.boolValue { applied.select(automatic: mode) }
        for field in applied.activeFields {
            if let value = changes[field.rawValue]?.intValue, field.bounds.contains(value), self[field] != nil {
                applied.values[field] = value
            }
        }
        return applied
    }

    /// Unlike the offline fixture, a live mode change does not rewrite its unchanged setpoint.
    /// Use the same field validators as the standard Cooling page before selecting the changed keys.
    func liveChanges(from baseline: Self) throws -> [String: JSONValue] {
        if !reportsMode {
            // Nothing is known about the current mode, so a chosen mode is always a change.
            switch automatic {
            case true?: return ["autofanspeed": .integer(1)]
            case false?:
                guard let speed = self[.manual] else { return [:] }
                return ["autofanspeed": .integer(0), Field.manual.rawValue: .integer(Int64(speed))]
            case nil: return [:]
            }
        }
        guard let automatic, baseline.supportsMode(automatic: automatic), supportsMode(automatic: automatic) else {
            throw MinerToolError.message("Cooling configuration is unavailable. Refresh the miner first.")
        }
        if automatic && !requiresAutoTarget && self[.target] == nil {
            return automatic != baseline.automatic ? ["autofanspeed": .integer(automaticValue)] : [:]
        }
        var validated = try MinerTuningDraft.coolingPayload(
            automatic: automatic, manualSpeed: self[.manual].map(String.init) ?? "",
            target: self[.target].map(String.init) ?? ""
        ).objectValue ?? [:]
        if automatic, let minimum = self[.minimum], minimum != baseline[.minimum] {
            validated[Field.minimum.rawValue] = try MinerTuningDraft.minimumFanSpeedPayload(String(minimum))
                .objectValue?[Field.minimum.rawValue]
        }
        return validated.compactMapValues { $0 }.filter { key, _ in
            if key == "autofanspeed" { return automatic != baseline.automatic }
            guard let field = Field(rawValue: key) else { return false }
            return baseline[field] != nil && self[field] != baseline[field]
        }.merging(automatic && automatic != baseline.automatic
                  ? ["autofanspeed": .integer(automaticValue)] : [:]) { _, new in new }
    }
}

/// The demo has no send closure. Only the separate live phone route supplies a destination.
struct MinerCoolingPreview: View {
    struct LiveDestination {
        let target: String
        let save: @MainActor (MinerCoolingPreviewDraft, MinerCoolingPreviewDraft) async throws -> MinerCoolingPreviewDraft
    }

    let mode: FleetPreferences.DashboardMode
    let info: MinerInfo?
    let canEdit: Bool
    let minerName: String?
    private let live: LiveDestination?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var applied: MinerCoolingPreviewDraft
    @State private var draft: MinerCoolingPreviewDraft
    @State private var review: Review?
    @State private var result: String?
    @State private var failure: String?
    @State private var saveTask: Task<Void, Never>?

    init(mode: FleetPreferences.DashboardMode, info: MinerInfo?, canEdit: Bool,
         minerName: String? = nil, live: LiveDestination? = nil) {
        self.mode = mode
        self.info = info
        self.canEdit = canEdit
        self.minerName = minerName
        self.live = live
        // Seed once. Updating a reading must not overwrite a user's draft.
        let initial = MinerCoolingPreviewDraft(info: info)
        _applied = State(initialValue: initial)
        _draft = State(initialValue: initial)
    }

    #if DEBUG
    init(mode: FleetPreferences.DashboardMode, info: MinerInfo?, canEdit: Bool, minerName: String? = nil,
         live: LiveDestination? = nil, failure: String? = nil) {
        self.mode = mode
        self.info = info
        self.canEdit = canEdit
        self.minerName = minerName
        self.live = live
        let initial = MinerCoolingPreviewDraft(info: info)
        _applied = State(initialValue: initial)
        _draft = State(initialValue: initial)
        _failure = State(initialValue: failure)
    }
    #endif

    struct Review: Identifiable {
        struct Change: Identifiable {
            let id: String
            let title: String
            let current: String
            let requested: String
        }

        let id = UUID()
        let changes: [String: JSONValue]
        let json: String
        let summary: [Change]

        init(changes: [String: JSONValue], baseline: MinerCoolingPreviewDraft) throws {
            self.changes = changes
            json = try JSONValue.object(changes).prettyPrinted()
            var summary: [Change] = []
            if let automatic = MinerCoolingPreviewDraft.automaticMode(changes["autofanspeed"]) {
                summary.append(Change(id: "mode", title: "Fan mode",
                                      current: baseline.automatic.map { $0 ? "Automatic" : "Manual" } ?? "Not reported",
                                      requested: automatic ? "Automatic" : "Manual"))
            }
            for field in [MinerCoolingPreviewDraft.Field.target, .minimum, .manual] {
                guard let value = changes[field.rawValue]?.intValue else { continue }
                let current = baseline.reportsMode ? baseline[field] : nil
                summary.append(Change(id: field.rawValue, title: field.title,
                                      current: current.map { "\($0) \(field.suffix)" } ?? "Not reported",
                                      requested: "\(value) \(field.suffix)"))
            }
            self.summary = summary
        }
    }

    private var changes: [String: JSONValue] {
        if live != nil { return (try? draft.liveChanges(from: applied)) ?? [:] }
        return draft.changes(from: applied)
    }
    private var isApplying: Bool { saveTask != nil }
    private var showsControls: Bool {
        (canEdit || isApplying) && draft.hasControls
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            pageContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { pageContent }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings.cooling.preview")
        .background(FleetTheme.canvas)
        .navigationTitle("Cooling")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .principal) { MinerNavigationTitle(pageTitle: "Cooling") } }
        .sheet(item: $review) { request in reviewSheet(request) }
        .onDisappear { saveTask?.cancel() }
        // While saving, the post-write refresh can publish before the task has examined its result.
        // Reconcile once it finishes, including on a mismatch, without hiding its error message.
        .onChange(of: live == nil || isApplying ? nil : MinerCoolingPreviewDraft(info: info)) { _, value in
            guard let latest = value, latest != applied else { return }
            if !changes.isEmpty && failure == nil {
                failure = "Cooling settings changed on the miner. Review the latest values before applying."
            }
            result = nil
            review = nil
            applied = latest
            draft = latest
        }
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            MinerCoolingOverview(info: info, minerName: minerName ?? live?.target,
                                 isDemo: live == nil, isCurrent: canEdit)
            if showsControls {
                FleetMinerDetailGrid(
                    maximumColumns: FleetLayout.isMac && !dynamicTypeSize.isAccessibilitySize ? 2 : 1,
                    minimumColumnWidth: 340,
                    spacing: 14
                ) {
                    controls.disabled(isApplying)
                    applyPanel
                }
            } else {
                Label("Cooling controls unavailable for this miner.", systemImage: "lock")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fleetCard(padding: 16, border: FleetTheme.separator, cornerRadius: 18)
                if let failure { failureNotice(failure) }
            }
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label("Fan control", systemImage: "fan")
                .fleetFont(.headline, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityAddTraits(.isHeader)
            modeSelector
            Text(draft.automatic == true
                 ? (draft.reportsMode && draft[.target] != nil ? "Adjusts fan speed to reach your target." : "The miner adjusts its own fan speed.")
                 : draft.automatic == false ? "Keeps the fan at the speed you set."
                 : "This miner does not report its fan mode. Choose Automatic or Manual.")
                .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(draft.activeFields, id: \.self) { field in
                if let value = draft[field] {
                    adjuster(field, value: value)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 18)
    }

    private var applyPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Cooling changes", systemImage: "checkmark.shield")
                .fleetFont(.headline, weight: .semibold)
                .accessibilityAddTraits(.isHeader)
            Label("High targets or low fan speeds can overheat the miner.", systemImage: "exclamationmark.triangle")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.warning)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            actions
            if review == nil, let failure { failureNotice(failure) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 18)
    }

    private var modeTitle: String { draft.automatic == true ? "Automatic" : "Manual" }

    @ViewBuilder private var modeSelector: some View {
        let supportsBothModes = draft.supportsMode(automatic: true) && draft.supportsMode(automatic: false)
        let appliedModeIsUnavailable = applied.automatic.map { !applied.supportsMode(automatic: $0) } ?? false
        if supportsBothModes || draft.automatic == nil || appliedModeIsUnavailable {
            if dynamicTypeSize.isAccessibilitySize && supportsBothModes {
                // Keep one selector while letting the visible label grow instead of truncating inside a segment.
                let selection = Binding(get: { draft.automatic == true }, set: selectMode(automatic:))
                Menu {
                    Picker("Fan mode", selection: selection) {
                        Text("Automatic").tag(true)
                        Text("Manual").tag(false)
                    }
                } label: {
                    HStack {
                        Text(modeTitle)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.up.chevron.down")
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .accessibilityLabel("Fan mode")
                .accessibilityValue(modeTitle)
                .accessibilityIdentifier("cooling.mode.menu")
            } else {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 0))
                layout {
                    modeButton("Automatic", automatic: true, id: "cooling.mode.automatic")
                    modeButton("Manual", automatic: false, id: "cooling.mode.manual")
                }
                .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 26))
                .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(FleetTheme.separator).allowsHitTesting(false) }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Fan mode")
            }
        } else {
            Text("\(modeTitle) mode")
                .fleetFont(.subheadline, weight: .semibold)
                .accessibilityIdentifier("cooling.mode.fixed")
        }
    }

    private func modeButton(_ title: String, automatic: Bool, id: String) -> some View {
        let selected = draft.automatic == automatic
        let available = draft.supportsMode(automatic: automatic) || (!selected && applied.automatic == automatic)
        return Button {
            selectMode(automatic: automatic)
        } label: {
            Text(title)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(selected ? FleetTheme.ink : FleetTheme.secondary)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background {
                    if selected { Capsule().fill(FleetTheme.accent.opacity(0.24)).padding(3) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!available)
        .opacity(available ? 1 : 0.5)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func selectMode(automatic: Bool) {
        guard canEdit, !isApplying, draft.automatic != automatic else { return }
        if !draft.supportsMode(automatic: automatic) {
            guard applied.automatic == automatic else { return }
            draft = applied
        } else {
            draft.select(automatic: automatic)
        }
        FleetHaptics.light()
        result = nil
        failure = nil
    }

    private func adjuster(_ field: MinerCoolingPreviewDraft.Field, value: Int) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Text(field.title)
                .fleetFont(.subheadline, weight: .semibold)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            HStack(spacing: 6) {
                stepButton(field, increasing: false)
                Text("\(value) \(field.suffix)")
                    .fleetFont(.title3, weight: .semibold).monospacedDigit()
                    .frame(minWidth: 58, maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                    .accessibilityLabel("\(field.title): \(value) \(field.spokenUnit)")
                    .accessibilityIdentifier("cooling.\(field.rawValue).value")
                stepButton(field, increasing: true)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 12))
    }

    private func stepButton(_ field: MinerCoolingPreviewDraft.Field, increasing: Bool) -> some View {
        Button {
            FleetHaptics.light()
            draft.adjust(field, increasing: increasing)
            result = nil
            failure = nil
        } label: {
            Image(systemName: increasing ? "plus" : "minus")
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
        .buttonRepeatBehavior(.enabled)
        .disabled(draft.adjusted(field, increasing: increasing) == nil)
        .accessibilityLabel("\(increasing ? "Increase" : "Decrease") \(field.title.lowercased())")
        .accessibilityIdentifier("cooling.\(field.rawValue).\(increasing ? "increase" : "decrease")")
    }

    var actions: some View {
        let direct = mode == .essentials
        let title = direct ? "Apply Changes" : "Review Changes"
        let pending = direct && isApplying
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                guard canEdit, !isApplying, !changes.isEmpty else { return }
                if direct {
                    apply(changes)
                } else {
                    review = try? Review(changes: changes, baseline: applied)
                }
            } label: {
                FleetPendingButtonLabel(title: title, pendingTitle: "Applying…", isPending: pending)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(!canEdit || changes.isEmpty || isApplying)
            .accessibilityLabel(pending ? "Applying…" : title)
            .accessibilityIdentifier("cooling.commit")

            if let result {
                Label(result, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(FleetTheme.positive)
                    .accessibilityIdentifier("cooling.result")
            } else if failure == nil {
                Text(changes.isEmpty ? "No pending changes." : "Changes stay here until you \(direct ? "apply" : "review and apply") them.")
                    .foregroundStyle(FleetTheme.secondary)
                    .opacity(isApplying ? 0 : 1)
                    .accessibilityHidden(isApplying)
            }
        }
        .fleetFont(.footnote)
    }

    private func failureNotice(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .fleetFont(.footnote).foregroundStyle(FleetTheme.warning)
            .accessibilityIdentifier("cooling.error")
    }

    func reviewSheet(_ request: Review) -> some View {
        NavigationStack {
            reviewContent(request)
            .background(FleetTheme.canvas)
            .navigationTitle("Review cooling changes")
            .navigationBarTitleDisplayMode(.inline)
            #if os(iOS)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    reviewCancelButton
                }
            }
            #endif
        }
        .fleetMinerDialog(width: 720, height: request.summary.count == 1 ? 460 : 600)
        .interactiveDismissDisabled(isApplying)
    }

    @ViewBuilder private func reviewContent(_ request: Review) -> some View {
        #if os(macOS)
        redesignedReviewContent(request)
        #elseif os(iOS)
        if UIDevice.current.userInterfaceIdiom == .phone {
            redesignedReviewContent(request)
        } else {
            classicReviewContent(request)
        }
        #endif
    }

    private func redesignedReviewContent(_ request: Review) -> some View {
        MinerCoolingReviewPage(request: request, target: live?.target ?? minerName ?? "Sample miner", isDemo: live == nil) {
            #if os(macOS)
            HStack {
                reviewCancelButton
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                    .keyboardShortcut(.cancelAction)
                Spacer(minLength: 12)
                reviewApplyButton(request, size: .compact)
            }
            #else
            reviewApplyButton(request, size: .comfortable)
            #endif
        } status: {
            if let failure { failureNotice(failure) }
        }
    }

    private var reviewCancelButton: some View {
        Button("Cancel") { review = nil }
            .disabled(isApplying)
            .accessibilityIdentifier("cooling.review.cancel")
    }

    private func classicReviewContent(_ request: Review) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(live.map { "Apply these cooling settings to \($0.target)? Nothing is sent until you apply." }
                     ?? "Review the cooling settings for this change. This demo does not send a request.")
                    .fleetFont(.subheadline).foregroundStyle(FleetTheme.secondary)
                coolingReviewJSON(request.json)
                reviewApplyButton(request, size: .compact)
                if let failure { failureNotice(failure) }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
    }

    private func reviewApplyButton(_ request: Review, size: FleetPrimaryButtonStyle.Size) -> some View {
        Button {
            apply(request.changes)
        } label: {
            FleetPendingButtonLabel(title: "Apply Changes", pendingTitle: "Applying…", isPending: isApplying)
        }
        .buttonStyle(FleetPrimaryButtonStyle(size: size, fullWidth: !FleetLayout.isMac))
        .disabled(!canEdit || !showsControls || isApplying || request.changes != changes)
        .accessibilityLabel(isApplying ? "Applying…" : "Apply Changes")
        .accessibilityIdentifier("cooling.review.apply")
    }

    private func apply(_ changes: [String: JSONValue]) {
        guard canEdit, showsControls, !isApplying, !changes.isEmpty, self.changes == changes else { return }
        if let live {
            let baseline = applied, requested = draft
            failure = nil
            result = nil
            saveTask = Task { @MainActor in
                defer { saveTask = nil }
                do {
                    let readback = try await live.save(baseline, requested)
                    applied = readback
                    draft = readback
                    result = "Cooling changes verified on \(live.target)."
                    review = nil
                    FleetHaptics.success()
                } catch {
                    failure = error.localizedDescription
                    FleetHaptics.error()
                }
            }
            return
        }
        applied = applied.applying(changes)
        draft = applied
        result = "Applied in this demo. Nothing sent."
        review = nil
        FleetHaptics.success()
    }
}

@MainActor private func coolingReviewJSON(_ json: String, fillsHeight: Bool = false) -> some View {
    MinerControlsCard(fillsHeight: fillsHeight) {
        Label("JSON preview", systemImage: "curlybraces")
            .fleetFont(.headline, weight: .semibold)
            .accessibilityAddTraits(.isHeader)
        Text(json)
            .fleetFont(.body, design: .monospaced)
            .textSelection(.enabled)
            .accessibilityIdentifier("cooling.review.json")
    }
}

struct MinerCoolingReviewPage<Action: View, Status: View>: View {
    let request: MinerCoolingPreview.Review
    let target: String
    let isDemo: Bool
    @ViewBuilder let action: Action
    @ViewBuilder let status: Status
    @Environment(\.dynamicTypeSize) private var typeSize

    private var usesColumns: Bool { FleetLayout.isMac && !typeSize.isAccessibilitySize }

    var body: some View {
        ViewThatFits(in: .vertical) {
            pageContent.fixedSize(horizontal: false, vertical: true)
            ScrollView { pageContent }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            action
                .fleetReadableWidth()
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity)
                .background(FleetTheme.canvas)
                .overlay(alignment: .top) { Divider() }
        }
        .foregroundStyle(FleetTheme.ink)
        .fleetPerformanceScreen("Review cooling changes")
    }

    private var pageContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            status
            #if os(macOS)
            FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 260, spacing: 16) {
                changeSummary
                coolingReviewJSON(request.json, fillsHeight: usesColumns)
            }
            #else
            changeSummary
            coolingReviewJSON(request.json)
            #endif
            Label(warning, systemImage: "exclamationmark.triangle")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
    }

    private var header: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                #if os(macOS)
                Text("Review cooling changes")
                    .fleetFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                #endif
                Text("Target miner")
                    .fleetFont(.footnote, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                Text(target)
                    .fleetFont(FleetLayout.isMac ? .headline : .title2, weight: .bold)
                    .accessibilityAddTraits(FleetLayout.isMac ? [] : .isHeader)
                    .accessibilityIdentifier("cooling.review.target")
                if isDemo {
                    Text("Applies to this demo only.")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)

            if !typeSize.isAccessibilitySize {
                Image(systemName: "fan.fill")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 54, height: 54)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
        }
        .padding(16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var changeSummary: some View {
        MinerControlsCard(fillsHeight: usesColumns) {
            ForEach(request.summary) { change in
                if change.id != request.summary.first?.id { Divider().padding(.vertical, 3) }
                VStack(alignment: .leading, spacing: 9) {
                    Text(change.title)
                        .fleetFont(.headline)
                    let layout = typeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 9))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                    layout {
                        value(change.current, label: "Current", tint: FleetTheme.secondary)
                        if !typeSize.isAccessibilitySize {
                            Image(systemName: "arrow.forward")
                                .fleetFont(.footnote, weight: .semibold)
                                .foregroundStyle(FleetTheme.secondary)
                                .accessibilityHidden(true)
                        }
                        value(change.requested, label: "Requested", tint: FleetTheme.accent)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("cooling.review.change.\(change.id)")
            }
        }
    }

    private func value(_ value: String, label: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .fleetFont(.footnote, weight: .medium)
                .foregroundStyle(FleetTheme.secondary)
            Text(value)
                .fleetFont(.title3, weight: .semibold)
                .monospacedDigit()
                .foregroundStyle(tint)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 11))
    }

    private var warning: String {
        if MinerCoolingPreviewDraft.automaticMode(request.changes["autofanspeed"]) == false {
            return "Manual mode holds the selected fan speed. Low fan speeds can overheat the miner."
        }
        return "High temperature targets or low fan speeds can overheat the miner."
    }
}
