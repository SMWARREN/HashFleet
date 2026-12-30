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

extension MinerTuningSessionView {
    #if !HASHFLEET_DESKTOP_ADAPTER
    var acknowledgementKey: String {
        "app.hashfleet.tuningRiskAcknowledged.\(device.id.uuidString)"
    }

    var advancedSwitch: some View {
        MinerTuningAdvancedSwitch(isOn: Binding(
            get: { controlMode == .advanced },
            set: { controlMode = $0 ? .advanced : .easy }
        ))
        .disabled(editsLocked || hasUnfinishedEasyInput)
    }

    var resetButton: some View {
        Button("Reset draft", systemImage: "arrow.counterclockwise") { restoreDraft() }
            .labelStyle(.iconOnly)
            .disabled((!hasStagedChange && !hasUnfinishedEasyInput) || editsLocked)
            .accessibilityIdentifier("tuningSession.reset")
    }

    func reviewShortcut(action: @escaping () -> Void) -> some View {
        Button("Review JSON and apply", systemImage: "arrow.down.to.line.compact", action: action)
            .labelStyle(.iconOnly)
            .accessibilityIdentifier("tuningSession.jump.apply")
    }

    var compactAdvancedContent: some View {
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

    var modePicker: some View {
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
    @ViewBuilder var timedReview: some View {
        #if os(macOS)
        reviewSection
        #else
        TimelineView(.periodic(from: .now, by: MinerSnapshotFreshness.refreshInterval)) { _ in reviewSection }
        #endif
    }
    #endif

    /// Both board-wide inputs stay visible, with frequency above core voltage.
    var easyControlsSection: some View {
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

    func easyControlPrefix(_ field: MinerTuningEasyField) -> String {
        field == .frequency ? "tuningSession.master" : "tuningSession.voltage"
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    func easyDetails(proxy: ScrollViewProxy) -> some View {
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

    var safetyCard: some View {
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

    var reviewSection: some View {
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

    func restoreDraft() {
        restoreSetpoints(frequency: configuredFrequency, voltage: configuredVoltage)
        easyResetGeneration += 1
        invalidEasyFields.removeAll()
        #if !HASHFLEET_DESKTOP_ADAPTER
        focusedEasyField = nil
        #endif
        error = nil
        statusMessage = nil
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    func loadJournal() {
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

    func sendConfirmedTuningChange() {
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
                    restoreSetpoints(
                        frequency: readback.raw["frequency"]?.doubleValue,
                        voltage: readback.raw["coreVoltage"]?.doubleValue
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
