import SwiftUI
import HashFleetCore

/// Routes the supported miner settings screen while preserving the standalone tuning workspace.
struct MinerTuningPreviewRoute: View {
    let device: MinerDevice
    let store: FleetStore
    let insights: MiningInsightsStore?
    @Environment(\.fleetGuidedDemo) private var guidedDemo
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    private var usesPreview: Bool {
        #if os(macOS)
        !store.isPoolIconDemo && !guidedDemo && device.kind != .xmrig
        #else
        (store.isDemo ? NumberFirstPreview.tuning : NumberFirstPreview.usesLivePhoneLayouts)
            && horizontalSizeClass == .compact
            && !store.isPoolIconDemo && !guidedDemo && device.kind != .xmrig
        #endif
    }

    var body: some View {
        if usesPreview, let info = store.snapshot(for: device.id)?.info {
            let availability = NumberFirstPreview.minerAvailability(info, device: device, store: store)
            let coin = MinerMiningContext.resolve(info: info).pool?.coin
            MinerTuningPreview(
                mode: store.preferences.dashboardMode, device: device, store: store, info: info,
                isDemo: store.isDemo, canEdit: availability.tuning, insights: insights
            )
            .environment(\.minerNavigationIdentity, MinerNavigationIdentity(
                deviceName: device.name, poolName: nil, coin: coin,
                market: coin.flatMap { insights?.coinMarkets[$0] }
            ))
        } else {
            MinerTuningSessionView(device: device, store: store, insights: insights)
        }
    }
}

struct MinerTuningPreview: View {
    let mode: FleetPreferences.DashboardMode
    let device: MinerDevice
    let store: FleetStore
    let info: MinerInfo
    let isDemo: Bool
    let readings: MinerTuningPreviewReadings
    let canEdit: Bool
    let insights: MiningInsightsStore?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    @FocusState private var focus: MinerTuningPreviewDraft.Field?
    @State private var draft: MinerTuningPreviewDraft
    @State private var draftIdentity: MinerInlineActionState.Identity?
    @State private var review: MinerTuningPreviewDraft.Review?
    @State private var applied: MinerTuningPreviewDraft.Review?
    @State private var attempted: MinerTuningPreviewDraft.Review?
    @State private var isApplying = false
    @State private var error: String?
    @State private var statusMessage: String?
    @State private var showsInlineAdvanced = false
    @State private var showsFullAdvanced = false
    @State private var inlineAdvancedIsBusy = false

    private var isEssentials: Bool { mode == .essentials }
    /// Both modes share the new dial layout. Mode only changes apply-vs-review semantics.
    private var offersInlineAdvanced: Bool { !draft.fields.isEmpty || showsInlineAdvanced }

    init(mode: FleetPreferences.DashboardMode, device: MinerDevice, store: FleetStore, info: MinerInfo, isDemo: Bool,
         canEdit: Bool, insights: MiningInsightsStore?) {
        self.mode = mode
        self.device = device
        self.store = store
        self.info = info
        self.isDemo = isDemo
        readings = MinerTuningPreviewReadings(info: info)
        self.canEdit = canEdit
        self.insights = insights
        _draft = State(initialValue: MinerTuningPreviewDraft(info: info))
        _draftIdentity = State(initialValue: MinerInlineActionState.identity(from: info))
    }

    #if DEBUG
    init(mode: FleetPreferences.DashboardMode, device: MinerDevice, store: FleetStore, info: MinerInfo, isDemo: Bool,
         canEdit: Bool, insights: MiningInsightsStore?, draft: MinerTuningPreviewDraft? = nil,
         error: String? = nil, statusMessage: String? = nil, applied: MinerTuningPreviewDraft.Review? = nil,
         review: MinerTuningPreviewDraft.Review? = nil, showsInlineAdvanced: Bool = false, showsFullAdvanced: Bool = false) {
        self.mode = mode
        self.device = device
        self.store = store
        self.info = info
        self.isDemo = isDemo
        readings = MinerTuningPreviewReadings(info: info)
        self.canEdit = canEdit
        self.insights = insights
        _draft = State(initialValue: draft ?? MinerTuningPreviewDraft(info: info))
        _draftIdentity = State(initialValue: MinerInlineActionState.identity(from: info))
        _error = State(initialValue: error)
        _statusMessage = State(initialValue: statusMessage)
        _applied = State(initialValue: applied)
        _review = State(initialValue: review)
        _showsInlineAdvanced = State(initialValue: showsInlineAdvanced)
        _showsFullAdvanced = State(initialValue: showsFullAdvanced)
    }
    #endif

    private var pinsReadings: Bool {
        #if os(iOS)
        !textSize.isAccessibilitySize && verticalSizeClass != .compact
        #else
        false
        #endif
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                // A sibling of the scroll view stays tappable even when its content
                // has scrolled all the way to Review changes.
                if pinsReadings { pinnedHeader }
                tuningScroll(proxy: proxy)
            }
        }
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        .navigationTitle("Frequency & voltage")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { MinerNavigationTitle(pageTitle: "Frequency & voltage") }
            ToolbarItem(placement: FleetToolbarLocation.trailing) {
                if !showsInlineAdvanced, focus == nil, draft.text != draft.configured.mapValues(MinerTuningDraft.numericText) {
                    Button("Reset draft", systemImage: "arrow.counterclockwise") {
                        FleetHaptics.medium()
                        if isDemo {
                            draft.reset()
                        } else if let draftIdentity, MinerInlineActionState.identity(from: info) == draftIdentity {
                            draft = MinerTuningPreviewDraft(info: info)
                        }
                        applied = nil
                        attempted = nil
                        error = nil
                        statusMessage = nil
                    }
                    .disabled(isApplying)
                    .labelStyle(.iconOnly)
                    .accessibilityIdentifier("tuning.preview.reset")
                }
            }
        }
        .fleetEditingDone(focus != nil, identifier: "tuning.preview.done") { focus = nil }
        .tint(FleetTheme.accent)
        .navigationDestination(isPresented: $showsFullAdvanced) {
            MinerTuningSessionView(device: device, store: store, insights: insights, reviewPresentation: $showsFullAdvanced)
        }
        .onChange(of: showsInlineAdvanced || showsFullAdvanced) { _, presented in
            // The detailed workspace owns its own draft. Refresh a clean Easy draft on return.
            if !presented, !isDemo, let draftIdentity, MinerInlineActionState.identity(from: info) == draftIdentity,
               draft.text == draft.configured.mapValues(MinerTuningDraft.numericText) {
                draft = MinerTuningPreviewDraft(info: info)
                statusMessage = nil
            }
        }
        .sheet(item: $review) { request in
            MinerTuningPreviewReview(request: request,
                                     target: isDemo ? device.name : "\(device.name) (\(device.address))",
                                     canConfirm: !isEssentials && canEdit && request == draft.review
                                        && request != attempted && !isApplying,
                                     isLive: !isDemo,
                                     isApplying: isApplying,
                                     attemptMessage: request == attempted ? (error ?? statusMessage) : nil) {
                guard !isEssentials, canEdit, request == draft.review, request != attempted, !isApplying else { return }
                if isDemo {
                    applied = request
                    review = nil
                } else {
                    apply(request)
                }
            }
        }
    }

    private func tuningScroll(proxy: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if !pinsReadings { tuningHeader }
                if !showsInlineAdvanced {
                    if canEdit, !draft.fields.isEmpty {
                        editor
                        applyAction
                    } else {
                        Label("Tuning controls unavailable for this miner.", systemImage: "lock")
                            .fleetFont(.subheadline).foregroundStyle(FleetTheme.secondary)
                    }
                }
                // Keep the Advanced draft mounted, not its dials, when the switch is off.
                Group {
                    MinerTuningSessionView(device: device, store: store, insights: insights, inlineAdvanced: .init(
                        isExpanded: $showsInlineAdvanced, isBusy: $inlineAdvancedIsBusy,
                        jumpToReview: {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                                proxy.scrollTo("tuningSession.applySection", anchor: .top)
                            }
                        }
                    ))
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
        .fleetRevealEditingField(focus, using: proxy)
    }

    private var pinnedHeader: some View {
        tuningHeader
            .padding(.horizontal, FleetLayout.pagePadding)
            .padding(.vertical, 8)
            .fleetReadableWidth()
            .background(FleetTheme.canvas)
    }

    private var tuningHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            if FleetLayout.isMac {
                MinerTuningMasthead(deviceName: device.name) {
                    advancedSwitch.fixedSize(horizontal: !textSize.isAccessibilitySize, vertical: false)
                }
            } else {
                advancedSwitch
            }
            if !showsInlineAdvanced {
                MinerTuningReadingsCard(
                    readings: readings,
                    isDemo: isDemo,
                    isConnected: MinerWriteAvailability.allows(store.snapshot(for: device.id))
                )
            }
        }
    }

    @ViewBuilder private var advancedSwitch: some View {
        if offersInlineAdvanced {
            MinerTuningAdvancedSwitch(isOn: $showsInlineAdvanced)
                .disabled(isApplying || inlineAdvancedIsBusy || focus != nil)
        }
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            MinerControlsHeader(title: isEssentials ? "Adjust settings" : "Tuning draft",
                                subtitle: "Board-wide frequency and core voltage.",
                                symbol: "slider.horizontal.3")
                .padding(.horizontal, 2)
            FleetMinerDetailGrid(
                maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                minimumColumnWidth: 285,
                spacing: 8
            ) {
                ForEach(draft.fields) { field in
                    fieldCard(field)
                }
            }
        }
    }

    private func fieldCard(_ field: MinerTuningPreviewDraft.Field) -> some View {
        let tint = field == .frequency ? FleetTheme.accent : FleetTheme.chartThird
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 9) {
                Image(systemName: field == .frequency ? "gauge.with.dots.needle.67percent" : "bolt")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(field.title).fleetFont(.headline, weight: .semibold)
                    Text("Configured \(field.formatted(draft.configured[field]))")
                        .fleetFont(.caption).foregroundStyle(FleetTheme.secondary).monospacedDigit()
                        .accessibilityIdentifier("tuning.preview.\(field.rawValue).configured")
                }
            }
            HStack(spacing: 7) {
                step(field, increasing: false)
                fieldInput(field)
                step(field, increasing: true)
            }
            if draft.value(for: field) == nil, focus != field {
                Text(field == .frequency ? "Enter a valid frequency." : "Enter a valid whole-number voltage.")
                    .fleetFont(.caption).foregroundStyle(FleetTheme.warning)
                    .accessibilityIdentifier("tuning.preview.\(field.rawValue).error")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: 12, border: tint.opacity(0.24), cornerRadius: 16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tuning.preview.fieldCard.\(field.rawValue)")
    }

    private func fieldInput(_ field: MinerTuningPreviewDraft.Field) -> some View {
        HStack(spacing: 5) {
            if !textSize.isAccessibilitySize {
                Text("Draft").fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
            }
            TextField("Value", text: Binding(get: { draft.text[field] ?? "" }, set: { edit(field, $0) }))
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
                .monospacedDigit()
                .focused($focus, equals: field)
                #if os(iOS)
                .keyboardType(field == .frequency ? .decimalPad : .numberPad)
                #endif
                .onSubmit { focus = nil }
                .frame(minHeight: 44)
                .accessibilityLabel("Draft \(field.title) in \(field.unit)")
                .accessibilityIdentifier("tuning.preview.\(field.rawValue).input")
            Text(field.unit).fleetFont(.caption2).foregroundStyle(FleetTheme.secondary).accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .padding(.horizontal, 9)
        .frame(maxWidth: .infinity)
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(focus == field ? FleetTheme.accent : FleetTheme.separator)
                .allowsHitTesting(false)
        }
        .id(field)
    }

    private func edit(_ field: MinerTuningPreviewDraft.Field, _ value: String) {
        draft.edit(field, value)
        applied = nil
        attempted = nil
        error = nil
        statusMessage = nil
    }

    private func writeAuthorized(for request: MinerTuningPreviewDraft.Review) -> Bool {
        guard !store.isDemo, let draftIdentity,
              let snapshot = store.snapshot(for: device.id),
              let currentInfo = snapshot.info,
              MinerWriteAvailability.allows(
                snapshot, device: device, currentDevices: store.devices, isDemo: store.isDemo
              ),
              MinerInlineActionState.identity(from: currentInfo) == draftIdentity,
              MinerTuningPreviewDraft.configuration(from: currentInfo) == draft.configured,
              request == draft.review else { return false }
        return true
    }

    private func apply(_ request: MinerTuningPreviewDraft.Review) {
        guard !isApplying, request != attempted, canEdit, let draftIdentity, writeAuthorized(for: request) else {
            error = "The miner connection or configured settings changed. Check the current settings before trying again."
            return
        }
        let baseline = draft.configured
        attempted = request
        isApplying = true
        error = nil
        statusMessage = nil
        Task { @MainActor in
            defer { isApplying = false }
            do {
                let result = try await MinerTuningApplyService(session: store.session).apply(
                    device: device, payload: request.payload, isDemo: isDemo,
                    validatePreflight: { fresh in
                        guard MinerInlineActionState.identity(from: fresh) == draftIdentity,
                              MinerTuningPreviewDraft.configuration(from: fresh) == baseline else {
                            throw MinerTuningApplyService.ApplyError.blocked(
                                "The miner's configured tuning changed during review. No change was sent. Refresh and review the current settings."
                            )
                        }
                    },
                    writeAuthorized: { writeAuthorized(for: request) }
                )
                switch result {
                case .verified(let fresh):
                    guard store.devices.contains(where: {
                        $0.id == device.id && $0.address == device.address && $0.kind == device.kind
                    }), !store.isDemo, MinerInlineActionState.identity(from: fresh) == draftIdentity else {
                        FleetHaptics.error()
                        error = "The miner changed after verification. Check its current settings before retrying."
                        return
                    }
                    store.recordSuccessfulInfo(fresh, for: device.id, at: .now)
                    draft = MinerTuningPreviewDraft(info: fresh)
                    statusMessage = "Fresh readback verified the change."
                    review = nil
                    FleetHaptics.success()
                case .unverified(let message):
                    FleetHaptics.error()
                    error = message
                }
            } catch {
                FleetHaptics.error()
                self.error = error.localizedDescription
            }
        }
    }

    private func step(_ field: MinerTuningPreviewDraft.Field, increasing: Bool) -> some View {
        let next = draft.next(field, direction: increasing ? 1 : -1)
        return Button {
            if let next {
                FleetHaptics.light()
                edit(field, MinerTuningDraft.numericText(next))
            }
        } label: {
            Image(systemName: increasing ? "plus" : "minus")
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
        .disabled(next == nil || focus != nil)
        .accessibilityLabel("\(increasing ? "Increase" : "Decrease") \(field.title.lowercased())")
        .accessibilityIdentifier("tuning.preview.\(field.rawValue).\(increasing ? "increase" : "decrease")")
    }

    private var applyAction: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(isEssentials
                     ? "Changing frequency or voltage can increase heat and power use and damage hardware."
                     : "Tuning changes can increase heat and power and damage hardware.")
                    .accessibilityIdentifier("tuning.preview.risk")
            } icon: {
                Image(systemName: "exclamationmark.triangle").accessibilityHidden(true)
            }
            .foregroundStyle(FleetTheme.warning)
            let proposal = draft.review
            Button(isEssentials ? "Apply Changes" : "Review Changes") {
                guard canEdit, focus == nil, let proposal, proposal != applied, proposal != attempted,
                      !isApplying else { return }
                if isEssentials {
                    if isDemo {
                        applied = proposal
                    } else {
                        apply(proposal)
                    }
                } else {
                    review = proposal
                }
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
            .disabled(proposal == nil || proposal == applied || proposal == attempted || focus != nil || isApplying)
            .accessibilityIdentifier(isEssentials ? "tuning.preview.apply" : "tuning.preview.review")
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(FleetTheme.warning)
                    .accessibilityIdentifier("tuning.preview.result")
            } else if let statusMessage {
                Label(statusMessage, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(FleetTheme.positive)
                    .accessibilityIdentifier("tuning.preview.result")
            } else if isApplying {
                Label("Sending and checking current settings…", systemImage: "clock")
                    .foregroundStyle(FleetTheme.secondary)
            } else if applied != nil {
                Label(isEssentials ? "Applied in this demo. Nothing sent." : "Demo confirmed. No settings sent.",
                      systemImage: "checkmark.circle.fill")
                    .foregroundStyle(FleetTheme.positive)
                    .accessibilityIdentifier("tuning.preview.result")
            } else {
                Text(isEssentials ? "Changes stay here until you apply them." : "Nothing is sent while you edit.")
                    .foregroundStyle(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetFont(.footnote)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 16)
    }

    private var modePicker: some View {
        Picker("Tuner mode", selection: Binding(
            get: { showsFullAdvanced ? MinerTuningControlMode.advanced : .easy },
            set: {
                FleetHaptics.selection()
                showsFullAdvanced = $0 == .advanced
            }
        )) {
            ForEach(MinerTuningControlMode.allCases, id: \.self) { choice in
                Text(choice.displayName).tag(choice)
            }
        }
        .pickerStyle(.segmented)
        .disabled(isApplying || focus != nil || review != nil)
        .accessibilityIdentifier("tuning.preview.mode")
    }
}
