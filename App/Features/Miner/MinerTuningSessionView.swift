import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#else
import SwiftUI
#endif
import HashFleetCore

#if HASHFLEET_DESKTOP_ADAPTER
/// Implemented by the test target's intercept-all URLProtocol, never by the workspace.
protocol DesktopTuningFixtureTransport: AnyObject {}
#endif

/// A board-aware tuning workspace shared by the iPhone and the Mac-designed-for-iPad app.
///
/// The firmware settings endpoint exposes one frequency field for the board, not a writable
/// frequency per ASIC. The numbered cards make the ASIC layout easy to scan while every card edits
/// the same board-wide setpoint. Values beyond the reported reference are allowed for deliberate
/// overclock review, but turn red and remain subject to the existing final APPLY gate.
struct MinerTuningSessionView: View {
    let device: MinerDevice
    @Bindable var store: FleetStore

    #if HASHFLEET_DESKTOP_ADAPTER
    // The real workspace never supplies a fixture session. No implicit transport or journal.
    private let fixtureSession: URLSession?
    private let showsDesktopReadings: Bool
    @State private var isActive = false
    @State private var applyTask: Task<Void, Never>?
    @State private var verifiedFixtureReadback: MinerInfo?
    @State private var fixtureReviewBaseline: FixtureBaseline?
    private let controlMode: MinerTuningControlMode = .easy
    private let compactAdvanced = false
    #else
    struct InlineAdvanced {
        let isExpanded: Binding<Bool>
        let isBusy: Binding<Bool>
        let jumpToReview: () -> Void
    }

    var insights: MiningInsightsStore?
    private let reviewPresentation: Binding<Bool>?
    private let inlineAdvanced: InlineAdvanced?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    #if !os(macOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    @State private var journal: [MinerTuningJournalEntry] = []
    @State private var controlMode: MinerTuningControlMode = .easy
    @State private var showEasyDetails = false
    @FocusState private var focusedEasyField: MinerTuningEasyField?
    #endif

    @State private(set) var setpoints = MinerTuningSetpointState()
    @State private var riskAcknowledged = false
    @State private var isApplying = false
    @State private var applyReview: MinerTuningApplyReview?
    @State private var confirmedPayload: JSONValue?
    @State private var error: String?
    @State private var statusMessage: String?
    @State private var invalidEasyFields: Set<MinerTuningEasyField> = []
    @State private var easyResetGeneration = 0

    #if !HASHFLEET_DESKTOP_ADAPTER
    private var isStandaloneEssentials: Bool {
        #if os(iOS)
        inlineAdvanced == nil && reviewPresentation == nil && horizontalSizeClass == .compact
            && store.preferences.dashboardMode == .essentials
        #else
        false
        #endif
    }
    var compactAdvanced: Bool { inlineAdvanced != nil || isStandaloneEssentials }
    private var isActive: Bool { inlineAdvanced?.isExpanded.wrappedValue ?? true }

    private var isEditingCustomValue: Bool {
        #if os(macOS)
        // No software keyboard covers the review bar on Mac, and focus can linger indefinitely.
        false
        #else
        focusedEasyField != nil
        #endif
    }
    #endif
    var editsLocked: Bool { isApplying || applyReview != nil || confirmedPayload != nil }

    /// Valid typing is staged immediately on Mac, so only invalid text blocks mode changes or Apply.
    private var hasUnfinishedEasyInput: Bool {
        #if os(macOS) || HASHFLEET_DESKTOP_ADAPTER
        !invalidEasyFields.isEmpty
        #else
        isEditingCustomValue || !invalidEasyFields.isEmpty
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    init(device: MinerDevice, store: FleetStore, fixtureSession: URLSession? = nil, showsDesktopReadings: Bool = false) {
        self.device = device
        self.store = store
        self.fixtureSession = fixtureSession
        self.showsDesktopReadings = showsDesktopReadings
    }
    #else
    init(device: MinerDevice, store: FleetStore, insights: MiningInsightsStore? = nil,
         reviewPresentation: Binding<Bool>? = nil, inlineAdvanced: InlineAdvanced? = nil) {
        self.device = device
        self.store = store
        self.insights = insights
        self.reviewPresentation = reviewPresentation
        self.inlineAdvanced = inlineAdvanced
        _controlMode = State(initialValue: reviewPresentation == nil && inlineAdvanced == nil ? .easy : .advanced)
    }
    #endif

    /// True when either dial is past the firmware's reported reference.
    var isAnyBeyondReference: Bool { isBeyondReference || isVoltageBeyondReference }

    var frequency: Double { setpoints.frequency ?? 0 }
    var coreVoltage: Double { setpoints.coreVoltage ?? 0 }
    var frequencyBinding: Binding<Double> {
        Binding(get: { frequency }, set: {
            #if HASHFLEET_DESKTOP_ADAPTER
            guard !editsLocked else { return }
            #endif
            setpoints.editFrequency($0)
            error = nil
            statusMessage = nil
        })
    }
    var voltageBinding: Binding<Double> {
        Binding(get: { coreVoltage }, set: {
            #if HASHFLEET_DESKTOP_ADAPTER
            guard !editsLocked else { return }
            #endif
            setpoints.editVoltage($0)
            error = nil
            statusMessage = nil
        })
    }
    var voltageRestriction: String? {
        MinerTuningHardwarePolicy.restriction(
            device: device, voltage: setpoints.voltageEdited ? setpoints.coreVoltage : nil, info: info
        )
    }

    private var changedFields: (frequency: Bool, coreVoltage: Bool) {
        (frequency: setpoints.frequencyEdited, coreVoltage: setpoints.voltageEdited)
    }

    private var isDemo: Bool { store.isDemo }

    private var canWrite: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        guard let fixtureSession, let protocols = fixtureSession.configuration.protocolClasses,
              protocols.count == 1, protocols[0] is DesktopTuningFixtureTransport.Type,
              (try? device.validatedURL())?.host == "tuning-fixture.invalid", device.kind == .espMiner,
              device.keychainCredentialReference == nil, isActive,
              store.visibleDevices.contains(where: {
                  $0.id == device.id && $0.address == device.address && $0.kind == device.kind
                      && $0.firmwareFamily == device.firmwareFamily && $0.keychainCredentialReference == nil
              }) else { return false }
        return MinerWriteAvailability.allows(store.snapshot(for: device.id), device: device,
                                             currentDevices: store.visibleDevices, isDemo: store.isDemo)
        #else
        !isDemo
            && isActive
            && store.visibleDevices.contains(where: { $0.id == device.id && $0.address == device.address })
            && MinerWriteAvailability.allows(store.snapshot(for: device.id))
            && (inlineAdvanced == nil || info.map { NumberFirstPreview.minerAvailability($0, device: device, store: store).tuning } == true)
        #endif
    }

    private var isOffline: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        !isDemo && !canWrite
        #else
        !store.isDemo && !MinerWriteAvailability.allows(store.snapshot(for: device.id))
        #endif
    }

    /// Only the dials the user actually moved are sent, so an untouched value is never rewritten.
    private var stagedPayload: JSONValue? { setpoints.payload }

    private var stagedJSON: String? { formattedJSON(stagedPayload) }

    private func formattedJSON(_ payload: JSONValue?) -> String? {
        guard let payload else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(payload) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private var hasStagedChange: Bool { setpoints.hasChanges }

    private var snapshotDate: Date? { store.snapshot(for: device.id)?.updatedAt }

    #if HASHFLEET_DESKTOP_ADAPTER
    var info: MinerInfo? { verifiedFixtureReadback ?? store.snapshot(for: device.id)?.info }

    static func isAvailableForDesktopReadings(device: MinerDevice, store: FleetStore) -> Bool {
        guard device.kind == .espMiner else { return false }
        let info = DesktopMinerSettingsSnapshot(device: device, store: store).info
        let family = info?.raw["firmwareFamily"]?.stringValue ?? device.firmwareFamily
        let capabilities = MinerDriverCapabilities.forFamily(family)
        return capabilities.canSetFrequency || capabilities.canSetVoltage
    }

    var body: some View {
        if showsDesktopReadings { readOnlyWorkspace } else { fixtureWorkspace }
    }

    private var readOnlyWorkspace: some View {
        let snapshot = DesktopMinerSettingsSnapshot(device: device, store: store)
        let configured = snapshot.info.map(MinerTuningPreviewDraft.configuration(from:)) ?? [:]
        let readings = snapshot.info.map(MinerTuningPreviewReadings.init(info:))
        let family = snapshot.info?.raw["firmwareFamily"]?.stringValue ?? device.firmwareFamily
        let measuredOnly = MinerTuningPreviewDraft.voltageIsMeasuredOnly(family: family)
        let measuredVoltage = readings?.voltage ?? (measuredOnly
            ? MinerTuningSessionMath.validMeasuredVoltage(snapshot.info?.raw["coreVoltage"]?.doubleValue) : nil)
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Frequency & voltage")
                    .desktopTextAccessibility(id: "tuningSession.screen", isHeading: true)
                    .fleetFont(.title2, weight: .semibold)
                Text(device.name).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                Text(snapshot.source)
                    .desktopTextAccessibility(id: "tuningSession.source")
                    .fleetFont(.footnote).fleetOverviewInk(FleetTheme.secondary)
                MinerControlsCard {
                    MinerControlsHeader(title: "Board-wide settings", subtitle: "Reported settings and measurements only. Changes are unavailable on Windows.", symbol: "chip")
                    tuningReading("Configured frequency", .frequency, configured[.frequency], id: "configured.frequency")
                    tuningReading("Measured frequency", .frequency, readings?.clock, id: "measured.frequency")
                    if !measuredOnly {
                        tuningReading("Configured core voltage", .coreVoltage, configured[.coreVoltage], id: "configured.voltage")
                    }
                    tuningReading("Measured core voltage", .coreVoltage, measuredVoltage, id: "measured.voltage")
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetOverviewInk(FleetTheme.ink)
        .background(FleetTheme.canvas)
    }

    private func tuningReading(_ label: String, _ field: MinerTuningPreviewDraft.Field, _ value: Double?, id: String) -> some View {
        let text = field.formatted(value)
        return VStack(alignment: .leading, spacing: 4) {
            Text(label).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
            Text(text).desktopTextAccessibility(id: "tuningSession.reported.\(id)", spokenText: "\(label), \(text)")
                .fleetFont(.body, weight: .semibold).fleetOverviewInk(FleetTheme.ink)
        }
    }

    private var fixtureWorkspace: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Frequency & voltage")
                    .desktopTextAccessibility(id: "tuningSession.screen", isHeading: true)
                    .fleetFont(.title2, weight: .semibold)
                Text(device.name).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                if fixtureSession != nil && !isDemo {
                    Text("Synthetic fixture only. No live miner can be changed from this screen.")
                        .fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
                }
                easyControlsSection
                Button("Reset draft") { if !editsLocked { restoreDraft() } }
                    .desktopSidebarControl("Reset draft", id: "tuningSession.reset")
                    .disabled((!hasStagedChange && !hasUnfinishedEasyInput) || editsLocked)
                reviewSection
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetOverviewInk(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .sheet(isPresented: Binding(get: { applyReview != nil }, set: { if !$0 { discardReview() } })) {
            if let review = applyReview {
                MinerTuningApplySheet(device: device, review: review) {
                    guard applyReview?.id == review.id else { return }
                    applyReview = nil
                    confirmedPayload = review.payload
                    sendConfirmedTuningChange()
                }
            }
        }
        .onAppear {
            isActive = true
            loadSetpointsIfAvailable()
        }
        .onChange(of: snapshotDate) {
            verifiedFixtureReadback = nil
            loadSetpointsIfAvailable()
        }
        .onDisappear {
            isActive = false
            discardReview()
            applyTask?.cancel()
        }
    }

    private func discardReview() {
        applyReview = nil
        fixtureReviewBaseline = nil
    }

    private struct FixtureBaseline {
        let identity: [String: String]
        let changedValues: JSONValue

        init?(info: MinerInfo?, setpoints: MinerTuningSetpointState) {
            guard let info else { return nil }
            var keys: [String: String] = [:]
            for key in ["ASICModel", "boardVersion", "macAddr"] {
                guard let value = Self.identityValue(info, key: key) else { return nil }
                keys[key] = value
            }
            identity = keys
            var values: [String: JSONValue] = [:]
            if setpoints.frequencyEdited, let baseline = setpoints.frequencyBaseline { values["frequency"] = .number(baseline) }
            if setpoints.voltageEdited, let baseline = setpoints.voltageBaseline { values["coreVoltage"] = .number(baseline) }
            changedValues = .object(values)
        }

        @MainActor func matches(_ info: MinerInfo?) -> Bool {
            guard let info, identity.allSatisfy({ Self.identityValue(info, key: $0.key) == $0.value }) else { return false }
            return MinerTuningApplyService.matches(changedValues, info: info)
        }

        private static func identityValue(_ info: MinerInfo, key: String) -> String? {
            guard let value = info.raw[key]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty else { return nil }
            return value.lowercased()
        }
    }

    #else
    private var pinsEasyReview: Bool {
        #if os(macOS)
        // The bottom safe-area inset never renders inside the Mac split-view detail stack,
        // which hid Apply entirely. Keep the review inline on Mac.
        false
        #else
        !dynamicTypeSize.isAccessibilitySize && verticalSizeClass != .compact
        #endif
    }

    var body: some View {
        presentedContent
            .tint(FleetTheme.accent)
            .environment(\.minerNavigationIdentity, navigationIdentity)
            .sheet(item: $applyReview, onDismiss: sendConfirmedTuningChange) { review in
                MinerTuningApplySheet(device: device, review: review) {
                    confirmedPayload = review.payload
                }
            }
            .onAppear {
                riskAcknowledged = UserDefaults.standard.bool(forKey: acknowledgementKey)
                if isActive { loadJournal() }
                loadSetpointsIfAvailable()
            }
            .onChange(of: isActive) { _, active in
                if active {
                    loadJournal()
                    loadSetpointsIfAvailable()
                }
            }
            .onChange(of: editsLocked) { _, locked in
                inlineAdvanced?.isBusy.wrappedValue = locked
            }
            .onChange(of: snapshotDate) { _, _ in
                loadSetpointsIfAvailable()
            }
            .onChange(of: riskAcknowledged) { _, acknowledged in
                UserDefaults.standard.set(acknowledged, forKey: acknowledgementKey)
            }
            .onChange(of: capabilityReport?.checkedAt) { _, _ in
                loadSetpointsIfAvailable()
            }
            .task(id: isActive ? device.id : nil) {
                guard isActive, !isDemo, capabilityReport?.asic == nil else { return }
                await store.capabilities.check(device: device, isDemo: false)
                loadSetpointsIfAvailable()
            }
    }

    @ViewBuilder private var presentedContent: some View {
        if let inlineAdvanced {
            if isActive {
                compactAdvancedContent
                    .toolbar {
                        ToolbarItem(placement: FleetToolbarLocation.trailing) { resetButton }
                        ToolbarItem(placement: FleetToolbarLocation.trailing) {
                            reviewShortcut(action: inlineAdvanced.jumpToReview)
                        }
                    }
            }
        } else {
            sessionPage
        }
    }

    private var sessionPage: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                if isStandaloneEssentials && pinsEasyReview {
                    advancedSwitch
                        .padding(.horizontal, FleetLayout.pagePadding)
                        .padding(.vertical, 8)
                        .fleetReadableWidth()
                        .background(FleetTheme.canvas)
                }
                sessionScroll(proxy: proxy)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tuningSession.screen")
            .background(FleetTheme.canvas)
            .foregroundStyle(FleetTheme.ink)
            .navigationTitle("Frequency & voltage")
            .fleetPerformanceScreen("Frequency & voltage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    MinerNavigationTitle(pageTitle: "Frequency & voltage")
                }
                ToolbarItem(placement: FleetToolbarLocation.trailing) {
                    resetButton
                }
                if !isEditingCustomValue || FleetLayout.isMac {
                    ToolbarItem(placement: FleetToolbarLocation.trailing) {
                        reviewShortcut {
                            if controlMode == .easy { showEasyDetails = true }
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                                proxy.scrollTo(controlMode == .easy ? "tuningSession.easyDetails" : "tuningSession.applySection", anchor: .top)
                            }
                        }
                    }
                }
            }
            .fleetEditingDone(
                isEditingCustomValue,
                identifier: "\(easyControlPrefix(focusedEasyField ?? .frequency)).keyboardDone"
            ) { focusedEasyField = nil }
        }
    }

    private func sessionScroll(proxy: ScrollViewProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: compactAdvanced ? 12 : 16) {
                if isStandaloneEssentials && !pinsEasyReview { advancedSwitch }
                if controlMode == .easy {
                    if !isStandaloneEssentials { modePicker }
                    easyControlsSection
                    if !pinsEasyReview {
                        timedReview.id("tuningSession.applySection")
                    }
                    easyDetails(proxy: proxy)
                } else if isStandaloneEssentials {
                    compactAdvancedContent
                } else {
                    TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { _ in
                        MinerTuningSessionHeader(
                            deviceName: device.name,
                            isDemo: isDemo,
                            isOffline: isOffline,
                            chipCount: chipCount,
                            chipCountWasReported: chipCountWasReported,
                            controlMode: controlMode
                        )
                    }
                    modePicker
                    safetyCard
                    advancedControlsSection
                    liveContextCard
                    MinerTuningReferenceCard(reference: reference, isDemo: isDemo)
                    LazyVStack(alignment: .leading, spacing: 16) {
                        asicSection(proxy: proxy)
                        timedReview.id("tuningSession.applySection")
                    }
                    MinerTuningJournalCard(journal: journal)
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .scrollIndicators(.hidden)
        .fleetEditingScroll()
        .fleetRevealEditingField(focusedEasyField, using: proxy)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if controlMode == .easy && pinsEasyReview && !isEditingCustomValue {
                timedReview
                    .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
                    .background(FleetTheme.canvas)
                    .accessibilityIdentifier("tuningSession.easyActionBar")
            }
        }
    }
    #endif
}

extension MinerTuningSessionView {
    #if !HASHFLEET_DESKTOP_ADAPTER
    private var acknowledgementKey: String {
        "app.hashfleet.tuningRiskAcknowledged.\(device.id.uuidString)"
    }

    private var advancedSwitch: some View {
        MinerTuningAdvancedSwitch(isOn: Binding(
            get: { controlMode == .advanced },
            set: { controlMode = $0 ? .advanced : .easy }
        ))
        .disabled(editsLocked || hasUnfinishedEasyInput)
    }

    private var resetButton: some View {
        Button("Reset draft", systemImage: "arrow.counterclockwise") { restoreDraft() }
            .labelStyle(.iconOnly)
            .disabled((!hasStagedChange && !hasUnfinishedEasyInput) || editsLocked)
            .accessibilityIdentifier("tuningSession.reset")
    }

    private func reviewShortcut(action: @escaping () -> Void) -> some View {
        Button("Review JSON and apply", systemImage: "arrow.down.to.line.compact", action: action)
            .labelStyle(.iconOnly)
            .accessibilityIdentifier("tuningSession.jump.apply")
    }

    private var compactAdvancedContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { _ in
                if isDemo || !canWrite {
                    Label(isDemo ? "Demo · no changes are sent" : "Read only · tuning changes unavailable",
                          systemImage: "lock.fill")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.warning)
                        .accessibilityIdentifier("tuningSession.writeRestriction")
                }
            }
            safetyCard
            advancedControlsSection
            timedReview.id("tuningSession.applySection")
        }
    }

    private var modePicker: some View {
        Picker("Tuner mode", selection: Binding(get: { controlMode }, set: { mode in
            if let reviewPresentation, mode == .easy {
                reviewPresentation.wrappedValue = false
            } else {
                controlMode = mode
            }
        })) {
            ForEach(MinerTuningControlMode.allCases, id: \.self) { mode in
                Text(mode.displayName).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .disabled(editsLocked || hasUnfinishedEasyInput)
        .accessibilityIdentifier("tuningSession.controlMode")
    }

    /// On Mac a TimelineView collapses to zero height inside the ScrollView/safe-area inset, which
    /// hid the whole review and Apply button. Snapshot updates already re-render this section.
    @ViewBuilder private var timedReview: some View {
        #if os(macOS)
        reviewSection
        #else
        TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { _ in reviewSection }
        #endif
    }
    #endif

    /// Both board-wide inputs stay visible, with frequency above core voltage.
    private var easyControlsSection: some View {
        MinerControlsCard {
            MinerControlsHeader(title: "Tuning", subtitle: "Board-wide frequency and core voltage.",
                                symbol: "slider.horizontal.3")
            #if HASHFLEET_DESKTOP_ADAPTER
            Divider()
            #else
            Divider().overlay(FleetTheme.separator)
            #endif
            easyControl(.frequency)
            #if HASHFLEET_DESKTOP_ADAPTER
            Divider()
            #else
            Divider().overlay(FleetTheme.separator)
            #endif
            easyControl(.voltage)
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .disabled(editsLocked)
        .accessibilityIdentifier("tuningSession.easyControlsSection")
        #endif
    }

    private func easyControl(_ field: MinerTuningEasyField) -> some View {
        var control = MinerTuningEasyControls(
            title: field == .frequency ? "Frequency" : "Core voltage", field: field,
            setpoint: field == .frequency ? frequencyBinding : voltageBinding,
            isBeyondReference: field == .frequency ? isBeyondReference : isVoltageBeyondReference,
            isRestricted: field == .voltage && voltageRestriction != nil,
            isEnabled: field == .frequency ? setpoints.frequency != nil : setpoints.coreVoltage != nil,
            accessibilityPrefix: easyControlPrefix(field),
            valueIdentifier: field == .frequency ? "tuningSession.frequencyValue" : "tuningSession.voltageValue",
            resetGeneration: easyResetGeneration,
            onValidityChanged: { valid in
                if valid { invalidEasyFields.remove(field) } else { invalidEasyFields.insert(field) }
            }
        )
        #if HASHFLEET_DESKTOP_ADAPTER
        control.editsLocked = editsLocked
        #else
        control.sessionFocus = $focusedEasyField
        #endif
        return control
    }

    private func easyControlPrefix(_ field: MinerTuningEasyField) -> String {
        field == .frequency ? "tuningSession.master" : "tuningSession.voltage"
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private func easyDetails(proxy: ScrollViewProxy) -> some View {
        DisclosureGroup(isExpanded: $showEasyDetails) {
            VStack(alignment: .leading, spacing: 16) {
                MinerTuningPayloadView(stagedJSON: stagedJSON)
                liveContextCard
                MinerTuningReferenceCard(reference: reference, isDemo: isDemo)
                asicSection(proxy: proxy)
                MinerTuningJournalCard(journal: journal)
            }
            .padding(.top, 12)
        } label: {
            Text("Technical details")
                .fleetFont(.subheadline, weight: .semibold)
                .frame(minHeight: 48)
                .id("tuningSession.easyDetails")
                .accessibilityIdentifier("tuningSession.easyDetails")
        }
        .disabled(editsLocked)
    }

    private var safetyCard: some View {
        MinerTuningSafetyCard(
            riskAcknowledged: $riskAcknowledged,
            isBeyondReference: isAnyBeyondReference,
            hasReference: referenceMaximum != nil || voltageReferenceMaximum != nil,
            voltageRestriction: voltageRestriction,
            compact: compactAdvanced
        )
    }
    #endif

    private var canReview: Bool {
        !editsLocked && !hasUnfinishedEasyInput && voltageRestriction == nil && hasStagedChange
            && riskAcknowledged && canWrite && stagedPayload != nil
    }

    private var reviewSection: some View {
        let json = stagedJSON
        return MinerTuningReview(
            mode: controlMode, compactAdvanced: compactAdvanced, summary: changeSummary, stagedJSON: json,
            riskAcknowledged: $riskAcknowledged, isBeyondReference: isAnyBeyondReference,
            voltageRestriction: voltageRestriction, isDemo: isDemo, isOffline: isOffline,
            isApplying: isApplying,
            canApply: canReview,
            error: invalidEasyFields.isEmpty ? error : "Correct the unfinished input or reset the draft before applying.",
            statusMessage: statusMessage
        ) {
            guard canReview, let payload = stagedPayload, let json = formattedJSON(payload) else { return }
            #if HASHFLEET_DESKTOP_ADAPTER
            let snapshotInfo = store.snapshot(for: device.id)?.info
            guard let baseline = FixtureBaseline(info: snapshotInfo, setpoints: setpoints), baseline.matches(snapshotInfo) else {
                error = "The miner identity or configured baseline changed. No tuning request was sent."
                return
            }
            fixtureReviewBaseline = baseline
            #endif
            applyReview = MinerTuningApplyReview(payload: payload, summary: changeSummary, json: json,
                                                isBeyondReference: isAnyBeyondReference)
        }
    }

    private var changeSummary: String {
        var changes: [String] = []
        if setpoints.frequencyEdited {
            changes.append("Frequency: \(formattedFrequency(setpoints.frequencyBaseline)) → \(formattedFrequency(frequency))")
        }
        if setpoints.voltageEdited {
            changes.append("Voltage: \(formattedVoltage(setpoints.voltageBaseline)) → \(formattedVoltage(coreVoltage))")
        }
        return changes.isEmpty ? "Choose a value. Nothing is sent while you edit." : changes.joined(separator: "\n")
    }

    private func loadSetpointsIfAvailable() {
        guard !isApplying else { return }
        setpoints.observe(configuredFrequency: configuredFrequency, configuredVoltage: configuredVoltage, reference: reference)
    }

    func restoreDraft() {
        setpoints.restore(configuredFrequency: configuredFrequency, configuredVoltage: configuredVoltage, reference: reference)
        easyResetGeneration += 1
        invalidEasyFields.removeAll()
        #if !HASHFLEET_DESKTOP_ADAPTER
        focusedEasyField = nil
        #endif
        error = nil
        statusMessage = nil
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private func loadJournal() {
        guard journal.isEmpty else { return }
        journal = MinerTuningJournalStore.load(deviceID: device.id)
        if journal.isEmpty {
            recordJournal(
                title: "Session opened",
                detail: "Watching the current frequency, core voltage and live miner readings."
            )
        }
    }

    private func recordJournal(title: String, detail: String) {
        journal = MinerTuningJournalStore.record(title: title, detail: detail, to: journal, deviceID: device.id)
    }
    #endif

    private func sendConfirmedTuningChange() {
        guard confirmedPayload != nil else { return }
        applyStagedChange()
    }

    func applyStagedChange() {
        defer { confirmedPayload = nil }
        #if HASHFLEET_DESKTOP_ADAPTER
        let baseline = fixtureReviewBaseline
        fixtureReviewBaseline = nil
        #endif
        guard !isApplying, !hasUnfinishedEasyInput, riskAcknowledged, canWrite, voltageRestriction == nil,
            let payload = confirmedPayload, payload == stagedPayload else {
            error = "The reviewed change is no longer available. Review the draft and connection before applying."
            return
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        guard let fixtureSession, let baseline, baseline.matches(store.snapshot(for: device.id)?.info) else {
            error = "The reviewed miner identity or configured baseline changed. No tuning request was sent."
            return
        }
        #endif
        let summary = appliedSummary(changedFields)
        isApplying = true
        error = nil
        statusMessage = nil
        let task = Task { @MainActor in
            defer {
                isApplying = false
                #if HASHFLEET_DESKTOP_ADAPTER
                applyTask = nil
                #endif
                loadSetpointsIfAvailable()
            }
            do {
                #if HASHFLEET_DESKTOP_ADAPTER
                try Task.checkCancellation()
                let result = try await MinerTuningApplyService(session: fixtureSession).apply(
                    device: device, payload: payload, isDemo: isDemo,
                    validatePreflight: { info in
                        guard baseline.matches(info) else {
                            throw MinerTuningApplyService.ApplyError.blocked(
                                "The fresh miner identity or configured baseline differs from the review. No tuning request was sent."
                            )
                        }
                    }, writeAuthorized: {
                        !Task.isCancelled && canWrite && riskAcknowledged && baseline.matches(store.snapshot(for: device.id)?.info)
                    }
                )
                guard isActive, !Task.isCancelled else { return }
                #else
                let result = try await MinerTuningApplyService().apply(
                    device: device, payload: payload, isDemo: isDemo, writeAuthorized: { canWrite }
                )
                #endif
                switch result {
                case .verified(let readback):
                    #if HASHFLEET_DESKTOP_ADAPTER
                    verifiedFixtureReadback = readback
                    #else
                    if store.visibleDevices.contains(where: { $0.id == device.id && $0.address == device.address }), !isDemo {
                        store.recordSuccessfulInfo(readback, for: device.id, at: .now)
                    }
                    #endif
                    setpoints.restore(
                        configuredFrequency: readback.raw["frequency"]?.doubleValue,
                        configuredVoltage: readback.raw["coreVoltage"]?.doubleValue,
                        reference: reference
                    )
                    statusMessage = "Verified \(summary) with a fresh miner readback."
                    #if HASHFLEET_DESKTOP_ADAPTER
                    easyResetGeneration += 1
                    #else
                    recordJournal(title: "Tuning applied", detail: "Verified board-wide setpoints: \(summary).")
                    #endif
                case .unverified(let message):
                    error = message
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    recordJournal(title: "Verification pending", detail: message)
                    #endif
                }
            } catch {
                #if HASHFLEET_DESKTOP_ADAPTER
                guard isActive, !Task.isCancelled else { return }
                #endif
                self.error = error.localizedDescription
                #if !HASHFLEET_DESKTOP_ADAPTER
                recordJournal(title: "Tuning request failed", detail: error.localizedDescription)
                #endif
            }
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        applyTask = task
        #else
        _ = task
        #endif
    }

    private func appliedSummary(_ changed: (frequency: Bool, coreVoltage: Bool)) -> String {
        var parts: [String] = []
        if changed.frequency { parts.append(formattedFrequency(frequency)) }
        if changed.coreVoltage { parts.append(formattedVoltage(coreVoltage)) }
        return parts.joined(separator: " and ")
    }
}
