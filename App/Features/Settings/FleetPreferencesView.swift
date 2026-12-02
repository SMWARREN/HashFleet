import SwiftUI
import HashFleetCore

struct FleetPreferencesView: View {
    enum EntryFocus: String {
        case externalData = "preferences.externalData"
        case telemetryStorage = "preferences.telemetryStorageEnabled"
    }

    @Bindable var preferences: FleetPreferences
    var store: FleetStore?
    var onPreviewCelebration: ((FleetCelebration.Kind) -> Void)?
    var entryFocus: EntryFocus?
    @State private var databaseSize: Int64 = 0
    @State private var showClearConfirmation = false
    @State private var isClearingTelemetry = false
    @State private var telemetryError: String?

    var body: some View {
        ScrollViewReader { proxy in
            preferencesForm
                .task {
                    guard let entryFocus else { return }
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    proxy.scrollTo(entryFocus.rawValue, anchor: .center)
                }
        }
        .fleetFont(.body)
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .fleetAppNavigation { $0.navigationTitle("Preferences") }
        // The board uses the compact inline header on every sub-page rather than an iOS large title.
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showClearConfirmation) {
            FleetClearTelemetryConfirmation(canClear: canClearTelemetry, onClear: clearTelemetry)
        }
    }

    private var preferencesForm: some View {
        FleetSettingsForm {
            preferencesHero
            appearanceSection
            orderSection
            monitoringSection
            if FleetLayout.isMac {
                FleetMenuBarSettingsSection(storage: store?.menuBarPreferenceStorage ?? .shared)
            }
            telemetrySection.fleetSectionFullWidth()
            externalDataSection.fleetSectionFullWidth()
            FleetNotificationSettingsSections(
                preferences: preferences,
                onPreviewCelebration: onPreviewCelebration
            )
        }
    }

    private var preferencesHero: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Fleet preferences")
                        .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                        .tracking(-0.7)
                        .foregroundStyle(FleetTheme.ink)
                    Text("Choose how your fleet looks, sorts, and updates.")
                        .fleetFont(.subheadline)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 54, height: 54)
                    .background(FleetTheme.canvas.opacity(0.8), in: RoundedRectangle(cornerRadius: 14))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(FleetTheme.accent.opacity(0.35))
                    }
                    .accessibilityHidden(true)
            }
            .padding(FleetLayout.isMac ? 20 : 16)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("preferences.hero")
        }
    }

    private func sectionHeading(_ title: String, symbol: String) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityHidden(true)
        }
        .fleetFont(.headline)
        .foregroundStyle(FleetTheme.ink)
        .accessibilityAddTraits(.isHeader)
    }

    private func sectionNote(_ message: String) -> some View {
        Text(message)
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var orderSection: some View {
        FleetSettingsSection {
            FleetSettingsRow {
                FleetSettingsPicker("Sort by", valueTitle: preferences.sort.title, selection: $preferences.sort,
                                    valueColor: FleetTheme.accent) {
                    ForEach(FleetPreferences.SortOption.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
            }
            .accessibilityIdentifier("preferences.sortOption")

            FleetSettingsRow(showsSeparator: false) {
                FleetSettingsPicker("Direction", valueTitle: preferences.ascending ? "Ascending" : "Descending",
                                    selection: $preferences.ascending, valueColor: FleetTheme.accent) {
                    Text("Ascending").tag(true)
                    Text("Descending").tag(false)
                }
            }
            .accessibilityIdentifier("preferences.ascending")
        } header: {
            sectionHeading("Miner order", symbol: "arrow.up.arrow.down")
        } footer: {
            sectionNote("Miners missing the selected reading or firmware appear last in either direction.")
        }
        .fleetSettingsSectionIdentifier("preferences.orderGroup")
    }

    private var appearanceSection: some View {
        FleetSettingsSection {
            FleetSettingsRow {
                FleetSettingsPicker("Color mode", valueTitle: preferences.appearance.title,
                                    selection: $preferences.appearance, valueColor: FleetTheme.accent) {
                    ForEach(FleetPreferences.Appearance.allCases) { appearance in
                        Text(appearance.title).tag(appearance)
                    }
                }
            }
            .accessibilityIdentifier("preferences.appearance")
            .fleetTourTarget("guide.appearance")
            FleetSettingsRow(showsSeparator: false) {
                Toggle("Compact miner cards", isOn: $preferences.compactCards)
            }
                .accessibilityIdentifier("preferences.compactCards")
        } header: {
            sectionHeading("Appearance", symbol: "circle.lefthalf.filled")
        } footer: {
            sectionNote(Self.appearanceNote)
        }
        .fleetSettingsSectionIdentifier("preferences.appearanceGroup")
    }

    private var monitoringSection: some View {
        FleetSettingsSection {
            FleetSettingsRow(showsSeparator: false) {
                Toggle("Realtime miner readings", isOn: $preferences.realtimeMonitoring)
            }
                .accessibilityIdentifier("preferences.realtimeMonitoring")
        } header: {
            sectionHeading("Live readings", symbol: "waveform.path")
        } footer: {
            sectionNote(
                "Readings stream in read-only mode while Fleet is open, with HTTP fallback. "
                    + "With streaming off, Fleet still fetches on open or refresh."
            )
        }
        .fleetSettingsSectionIdentifier("preferences.readingsGroup")
    }

    private static var appearanceNote: String {
        #if os(macOS)
        "System follows your Mac’s appearance. Compact cards fit more miners on screen."
        #else
        "System follows your device appearance. Compact cards fit more miners on screen. The Home Screen icon follows "
            + "\(FleetDeviceCopy.current.systemName) when icon appearance is Automatic."
        #endif
    }

    private var telemetrySection: some View {
        FleetSettingsSection {
            FleetSettingsRow {
                Toggle("Store telemetry history", isOn: $preferences.telemetryStorageEnabled)
            }
            .accessibilityIdentifier(EntryFocus.telemetryStorage.rawValue)
            .id(EntryFocus.telemetryStorage.rawValue)

            if preferences.telemetryStorageEnabled {
                FleetSettingsRow {
                    FleetSettingsPicker("Keep data for", valueTitle: preferences.telemetryRetention.title,
                                        selection: $preferences.telemetryRetention, valueColor: FleetTheme.accent) {
                        ForEach(FleetPreferences.TelemetryRetention.allCases) { retention in
                            Text(retention.title).tag(retention)
                        }
                    }
                }
                .accessibilityIdentifier("preferences.telemetryRetention")

                FleetSettingsRow {
                    LabeledContent("Database size") {
                        Text(formatBytes(databaseSize))
                            .foregroundStyle(FleetTheme.secondary)
                    }
                }
                .accessibilityIdentifier("preferences.databaseSize")

                FleetSettingsRow(showsSeparator: false) {
                    Button("Clear all telemetry data", role: .destructive) {
                        showClearConfirmation = true
                    }
                    .accessibilityIdentifier("preferences.clearTelemetry")
                }
                .disabled(!canClearTelemetry)
                if let telemetryError {
                    Label(telemetryError, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(FleetTheme.warning)
                        .accessibilityIdentifier("preferences.telemetryError")
                }
            }
        } header: {
            sectionHeading("Telemetry storage", symbol: "internaldrive")
        } footer: {
            sectionNote(
                "Save miner readings and achievements on this device for history charts and milestones. "
                    + "Older data is removed after the retention period. Turn this off to keep telemetry in memory only."
            )
        }
        .task {
            await updateDatabaseSize()
        }
        .onChange(of: preferences.telemetryStorageEnabled) { _, _ in
            Task { await updateDatabaseSize() }
        }
    }

    private var externalDataSection: some View {
        FleetSettingsSection {
            FleetSettingsRow(showsSeparator: false) {
                Toggle("Show external data", isOn: $preferences.externalDataEnabled)
            }
            .accessibilityIdentifier(EntryFocus.externalData.rawValue)
            .id(EntryFocus.externalData.rawValue)
        } header: {
            sectionHeading("Public network & pool data", symbol: "network")
        } footer: {
            sectionNote(
                "Fleet shows public Bitcoin and Bitcoin Cash data while open. Recognized CKPool and SoloFury slots, "
                    + "including fallback slots, also fetch pool and account statistics. Providers receive your public IP "
                    + "and the configured payout address for account lookups. Passwords and local miner addresses stay on device. "
                    + "Turn this off to keep Hash Fleet local-only."
            )
        }
    }

    private func updateDatabaseSize() async {
        databaseSize = await MinerTelemetryDatabase.shared.getDatabaseSize()
    }

    private var canClearTelemetry: Bool {
        preferences.telemetryStorageEnabled && !isClearingTelemetry && store?.isDemo != true
    }

    private func clearTelemetry() {
        guard canClearTelemetry else { return }
        isClearingTelemetry = true
        telemetryError = nil
        Task { @MainActor in
            defer { isClearingTelemetry = false }
            if let store {
                guard await store.clearAllTelemetryAndAchievements() else {
                    telemetryError = store.persistenceError
                    return
                }
            } else {
                do {
                    try await MinerTelemetryDatabase.shared.clearAllDataChecked()
                } catch {
                    telemetryError = "Unable to clear telemetry: \(error.localizedDescription)"
                    return
                }
            }
            await updateDatabaseSize()
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}

private struct FleetClearTelemetryConfirmation: View {
    let canClear: Bool
    let onClear: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Clear all telemetry data?", deviceName: "Stored on this device",
                                  symbol: "internaldrive", identifier: "telemetryClear.title")
                impact
                actions
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .fleetMinerDialog(width: 520, height: 350, startsCompactOnPhone: true)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("telemetryClear.sheet")
    }

    private var impact: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Permanent deletion", systemImage: "exclamationmark.triangle")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.destructive)
                .accessibilityAddTraits(.isHeader)
            Text("This deletes saved miner readings, chart history, and mining achievements from this device.")
                .accessibilityIdentifier("telemetryClear.impact")
            Divider().accessibilityHidden(true)
            Text("Hash Fleet starts a fresh history with new readings from your saved miners.")
                .accessibilityIdentifier("telemetryClear.freshHistory")
        }
        .fleetFont(.subheadline)
        .foregroundStyle(FleetTheme.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 14)
    }

    private var actions: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button("Keep data", role: .cancel) { dismiss() }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("telemetryClear.keep")
            Button(role: .destructive) {
                guard canClear else { return }
                dismiss()
                onClear()
            } label: {
                Text("Clear all data").foregroundStyle(FleetTheme.destructive)
            }
            .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
            .disabled(!canClear)
            .accessibilityIdentifier("telemetryClear.confirm")
        }
    }
}

/// The native status item uses the same stored preference from either settings page.
struct FleetMenuBarSettingsSection: View {
#if !os(macOS)
    @Environment(\.openURL) private var openURL
#endif
    @Environment(\.scenePhase) private var scenePhase
    let storage: FleetMenuBarPreferenceStorage
    @State private var menuBarVisibility: FleetMenuBarVisibilityMode
    @State private var menuBarStatusMessage: String?

    init(storage: FleetMenuBarPreferenceStorage) {
        self.storage = storage
        _menuBarVisibility = State(initialValue: storage.load())
    }

    var body: some View {
        FleetSettingsSection {
            FleetSettingsRow(showsSeparator: false) {
                Toggle("Show fleet status", isOn: Binding(
                    get: { menuBarVisibility == .always },
                    set: { setMenuBarVisibility($0 ? .always : .hidden) }
                ))
            }
            .accessibilityIdentifier("preferences.macMenuBarVisibility")
            if let menuBarStatusMessage {
                Text(menuBarStatusMessage)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("preferences.macMenuBarStatus")
            }
        } header: {
            Label {
                Text("Mac menu bar")
            } icon: {
                Image(systemName: "menubar.rectangle")
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityHidden(true)
            }
            .fleetFont(.headline)
            .foregroundStyle(FleetTheme.ink)
        } footer: {
#if os(macOS)
            Text("Fleet status keeps updating after you close the workspace window and stops when you quit Hash Fleet.")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
#else
            Text(
                "The read-only fleet summary stays in the Mac menu bar after Hash Fleet closes. "
                    + "Turn this off to hide the system item. The companion never changes miner settings."
            )
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
#endif
        }
        .fleetSettingsSectionIdentifier("preferences.menuBarGroup")
        .onChange(of: scenePhase, initial: true) { _, phase in
            guard phase == .active else { return }
            menuBarVisibility = storage.load()
        }
        .task(id: scenePhase) {
            while !Task.isCancelled {
                if scenePhase == .active {
                    menuBarVisibility = storage.load()
                }
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
    }

    private func setMenuBarVisibility(_ mode: FleetMenuBarVisibilityMode) {
        menuBarVisibility = mode
        guard storage.save(mode) else {
            menuBarStatusMessage = "Hash Fleet could not save the menu-bar preference."
            return
        }
        guard mode.shouldShow else {
            menuBarStatusMessage = "Fleet status is hidden from the Mac menu bar."
            return
        }

#if os(macOS)
        menuBarStatusMessage = "The native Hash Fleet menu bar is enabled. It continues until you quit the app."
#else
        Task { @MainActor in
            let accepted = await FleetExternalURL.open(FleetMenuBarLaunch.showURL, using: openURL)
            guard !Task.isCancelled else { return }
            menuBarStatusMessage = accepted
                ? "Fleet status is starting in the Mac menu bar."
                : "The separate Hash Fleet Menu Bar companion is not installed. Install it separately, then try again."
        }
#endif
    }
}

#Preview("Fleet preferences") {
    NavigationStack {
        FleetPreferencesView(
            preferences: FleetPreferences(defaults: UserDefaults(suiteName: "app.hashfleet.preferences-preview")!)
        )
    }
}
