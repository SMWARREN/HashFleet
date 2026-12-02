import SwiftUI

struct FleetLiveActivitySettingsPage: View {
    let store: FleetStore
    @Bindable var coordinator: FleetGlanceCoordinator
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        FleetSettingsForm {
            activityShowcase
            #if os(macOS)
            FleetSectionGrid(spacing: FleetLayout.sectionSpacing) {
                mobileSetupSection
                FleetMenuBarSettingsSection(storage: store.menuBarPreferenceStorage)
            }
            .fleetSectionFullWidth()
            #else
            privacySection
            localUpdatesSection
            #endif
        }
        .fleetFont(.body)
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .fleetAppNavigation { $0.navigationTitle("Live Activity") }
        .navigationBarTitleDisplayMode(.inline)
        .modifier(MonitoringErrorPresentation(coordinator: coordinator))
    }

    private var activityShowcase: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !typeSize.isAccessibilitySize ? 2 : 1,
                                 minimumColumnWidth: 290, spacing: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    introduction
                    #if !os(macOS)
                    activityControls
                    #endif
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                lockScreenPreview
            }
            .padding(FleetLayout.isMac ? 20 : 14)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        }
    }

    private var introduction: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Live Activity")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                    .tracking(-0.7)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("liveActivitySettings.title")
                Text(introductionNote)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 48, height: 48)
                .background(FleetTheme.canvas, in: Circle())
                .overlay { Circle().strokeBorder(FleetTheme.accent.opacity(0.35)).allowsHitTesting(false) }
                .accessibilityHidden(true)
        }
    }

    private var lockScreenPreview: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("Lock Screen preview", systemImage: "lock")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.secondary)
                .accessibilityAddTraits(.isHeader)
            FleetGlancePreviewCard(glance: store.glance, showsDetails: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func heading(_ title: String, symbol: String) -> some View {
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

    private func note(_ message: String) -> some View {
        Text(message)
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    #if os(macOS)
    private let introductionNote = "Preview fleet hashrate, power, and miner counts as they appear on your iPhone or iPad."

    private var mobileSetupSection: some View {
        FleetSettingsSection {
            MonitoringNoteRow(
                symbol: "iphone", title: "Start on your device",
                message: "On your iPhone or iPad, open App settings › Live Activity and choose Start Live Activity.",
                tint: FleetTheme.accent
            )
        } header: {
            heading("On iPhone and iPad", symbol: "lock.rectangle")
        } footer: {
            note("On supported iPhones, fleet readings also appear in the Dynamic Island.")
        }
        .fleetSettingsSectionIdentifier("liveActivitySettings.mobileSetup")
    }
    #else
    private let introductionNote = "Local readings from your miners. No remote service is required."

    private var activityControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            let isRunning = coordinator.hasLiveActivity
            HStack(spacing: 6) {
                Image(systemName: isRunning ? "circle.fill" : "circle")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(isRunning ? FleetTheme.positive : FleetTheme.secondary)
                    .accessibilityHidden(true)
                Text(isRunning ? "Running" : "Not running")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityIdentifier("liveActivitySettings.status")
            }

            if isRunning {
                Button(role: .destructive) {
                    Task { await coordinator.stop() }
                } label: {
                    Label("End Live Activity", systemImage: "stop.fill")
                }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .disabled(coordinator.isChangingActivity)
                .accessibilityIdentifier("monitoring.stopActivity")
            } else {
                Button {
                    Task { await coordinator.start(store.glance) }
                } label: {
                    Label(store.isDemo ? "Start sample Live Activity" : "Start Live Activity", systemImage: "play.fill")
                }
                .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: true))
                .disabled(store.visibleDevices.isEmpty || coordinator.isChangingActivity)
                .accessibilityIdentifier("monitoring.startActivity")
            }
            if coordinator.isChangingActivity {
                ProgressView("Updating Live Activity…")
            }
            note(activityNote)
        }
    }

    private var activityNote: String {
        if store.visibleDevices.isEmpty { return "Connect a miner in Fleet to get started." }
        if store.isDemo { return "The sample activity uses demo readings." }
        return "Starts only when you choose. Ending an activity keeps your miners running."
    }

    private var privacySection: some View {
        FleetSettingsSection {
            DisclosureGroup("What appears on my Lock Screen?") {
                note(
                    "Hashrate, reported power, and fleet counts appear on your Lock Screen and supported Dynamic Island. "
                        + "Miner addresses and credentials stay private."
                )
                .padding(.vertical, 4)
            }
            DisclosureGroup("Availability and privacy") {
                note(
                    "Allow Live Activities for Hash Fleet in Settings. \(FleetDeviceCopy.current.systemName) may end them automatically. "
                        + "Hash Fleet provides local updates without a push server."
                )
                .padding(.vertical, 4)
            }
        } header: {
            heading("Lock Screen and privacy", symbol: "lock.shield")
        }
    }

    private var localUpdatesSection: some View {
        FleetSettingsSection {
            FleetSettingsRow {
                MonitoringNoteRow(symbol: "wifi", title: "While Hash Fleet is open", message:
                    "While the app is open, monitoring reads your miners directly on their local network. Allow "
                        + "Local Network access and keep the miners reachable.")
            }
            FleetSettingsRow {
                MonitoringNoteRow(symbol: "arrow.clockwise", title: "Refresh from a widget", message:
                    "For a manual update without opening the app, enable widget sharing and local widget refresh "
                        + "in Widgets, then start a new Live Activity. Tap Refresh on the widget and unlock when asked. "
                        + "A successful complete read updates the matching activity.")
            }
            FleetSettingsRow {
                MonitoringNoteRow(symbol: "moon", title: "While the app is in the background", message:
                    "When the app is backgrounded or the phone is locked, iOS does not keep local monitoring running "
                        + "continuously just because Wi-Fi is connected. The system decides when to run occasional background updates.")
            }
            FleetSettingsRow(showsSeparator: false) {
                MonitoringNoteRow(symbol: "clock.badge.exclamationmark", title: "Readings become stale after one minute", message:
                    "If a refresh cannot complete, the last reading and its time stay visible. Stale means the reading is old. "
                        + "Return to your miners’ network and refresh to check their current status.")
            }
        } header: {
            heading("Updates on your Wi-Fi", symbol: "wifi")
        }
        .accessibilityIdentifier("monitoring.localUpdateExplanation")
    }
    #endif
}
