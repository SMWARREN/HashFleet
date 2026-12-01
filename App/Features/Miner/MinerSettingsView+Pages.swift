import SwiftUI
import HashFleetCore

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
            FleetMinerDetailGrid(
                maximumColumns: FleetLayout.isMac && !dynamicTypeSize.isAccessibilitySize ? 2 : 1,
                minimumColumnWidth: 340,
                spacing: 14
            ) {
                generalHostnameCard
                generalHistoryCard
            }
        } footer: {
            generalHistoryHelp
        }
    }

    private var generalHostnameCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            settingsHubHeader("Network identity", subtitle: "Identify this miner on your network.", symbol: "network")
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
            Spacer(minLength: 0)
            generalSaveButton("Save name", id: "settings.general.saveHostname", hasEdits: hostname != (info?.hostname ?? "")) {
                guard !hostname.isEmpty, hostname.range(of: "^[a-zA-Z0-9-]+$", options: .regularExpression) != nil else {
                    error = "Hostname may contain only letters, digits and hyphens."
                    return
                }
                submit(.settings, object: ["hostname": hostname])
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: FleetSurfaceSpacing.cardInset, border: FleetTheme.separator, cornerRadius: 20)
    }

    private var generalHistoryCard: some View {
        let intervalChanges = statsFrequency != nil && statsFrequency.map(Double.init) != info?.raw["statsFrequency"]?.doubleValue
        return VStack(alignment: .leading, spacing: 12) {
            settingsHubHeader("On-device history", subtitle: "Set how often the miner logs readings.", symbol: "clock")
            VStack(alignment: .leading, spacing: 6) {
                fieldLabel("Statistics interval").accessibilityHidden(true)
                generalIntervalPicker
            }
            fieldNote("statsFrequency", label: "the statistics interval")
            generalHistoryEstimate
            Spacer(minLength: 0)
            generalSaveButton("Save interval", id: "settings.general.saveInterval", hasEdits: intervalChanges) {
                do { submit(.settings, json: try MinerTuningDraft.statsFrequencyPayload(statsFrequency)) } catch {
                    self.error = error.localizedDescription
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: FleetSurfaceSpacing.cardInset, border: FleetTheme.separator, cornerRadius: 20)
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

    private var generalHistoryEstimate: some View {
        let retained = statsFrequency.flatMap(MinerTuningDraft.statsHistoryLabel)
        let value = retained.map { "About \($0)" } ?? (statsFrequency == 0 ? "Logging off" : "Choose an interval")
        return VStack(alignment: .leading, spacing: 4) {
            Label("Estimated history", systemImage: "chart.line.uptrend.xyaxis")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.chartThird)
            Text(value)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
            if retained != nil {
                Text("Roughly \(MinerTuningDraft.statsHistorySampleCount) samples · clears on restart")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            } else if statsFrequency == 0 {
                Text("The miner stops logging and frees its statistics buffer.")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(FleetTheme.chartThird.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings.general.retention")
    }

    private var generalHistoryHelp: some View {
        DisclosureGroup {
            Text("The miner stores these readings for its own charts. "
                 + "Hash Fleet’s Realtime miner readings setting is separate. "
                 + "Firmware support and sample thinning affect how much history the miner keeps.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .padding(.top, 6)
        } label: {
            Text("About on-device history")
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
                .frame(minHeight: 44, alignment: .leading)
        }
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 16)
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
            FleetMinerDetailGrid(
                maximumColumns: FleetLayout.isMac && !dynamicTypeSize.isAccessibilitySize ? 3 : 1,
                minimumColumnWidth: 270,
                spacing: 12
            ) {
                displayRotationCard
                displayColorsCard
                displayTimeoutCard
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

    private var displayRotationCard: some View {
        displayCard("Screen rotation", subtitle: "Set the orientation of the miner’s screen.", symbol: "rotate.right") {
            displayRotationPicker
            fieldNote("rotation", label: "screen rotation")
        } save: {
            displaySaveButton("Save rotation", setting: .rotation) {
                try MinerTuningDraft.rotationPayload(screenRotation)
            }
        }
    }

    private var displayRotationPicker: some View {
        let selected = screenRotation.map { "\($0)°" } ?? "Choose rotation"
        return Menu {
            Picker("Screen rotation", selection: $screenRotation) {
                Text("Choose rotation").tag(Optional<Int>.none)
                ForEach([0, 90, 180, 270], id: \.self) { angle in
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

    private var displayColorsCard: some View {
        displayCard("Screen colors", subtitle: "Swap light and dark pixels on the display.", symbol: "circle.lefthalf.filled") {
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
        } save: {
            displaySaveButton("Save screen colors", setting: .colors) {
                MinerTuningDraft.inversionPayload(screenInverted)
            }
        }
    }

    private var displayTimeoutCard: some View {
        displayCard("Display timeout", subtitle: "Set when the idle screen turns off.", symbol: "clock") {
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
        } save: {
            displaySaveButton("Save display timeout", setting: .timeout) {
                try MinerTuningDraft.displayTimeoutPayload(displayTimeout)
            }
        }
    }

    private func displayCard<Content: View, Save: View>(
        _ title: String, subtitle: String, symbol: String,
        @ViewBuilder content: () -> Content,
        @ViewBuilder save: () -> Save
    ) -> some View {
        VStack(alignment: .leading, spacing: FleetLayout.isMac ? 10 : 8) {
            settingsHubHeader(title, subtitle: subtitle, symbol: symbol)
            content()
            if FleetLayout.isMac { Spacer(minLength: 0) }
            save()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: FleetSurfaceSpacing.cardInset, border: FleetTheme.separator, cornerRadius: 20)
    }
}
