import SwiftUI
import HashFleetCore
#if os(iOS)
import UIKit
#endif

/// Validated configuration, not sensor data. A missing field never becomes an editable default.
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

@MainActor func coolingReviewJSON(_ json: String, fillsHeight: Bool = false) -> some View {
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
