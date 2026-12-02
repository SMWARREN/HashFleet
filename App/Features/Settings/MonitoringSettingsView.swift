import SwiftUI

struct MonitoringSettingsView: View {
    @Environment(\.fleetGuidedEssentials) private var guidedEssentials
    let store: FleetStore
    @Bindable var coordinator: FleetGlanceCoordinator
    /// Only the split workspace root owns a bound path. A Settings page pushed
    /// by presentation binding must retain view-based links above that root.
    var usesWorkspacePath = false
    // Keep the existing pool-demo closure last for trailing-closure call sites.
    var onPreviewCelebration: ((FleetCelebration.Kind) -> Void)?
    var showPoolIconDemo: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fleetStandalonePage) private var standalonePage
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @State private var showingFeatureTour = false
    @State var notificationsExpanded = false

    private enum Destination: String, Hashable {
        case fleet, widgets, liveActivity, achievements, temperatureAlerts, powerAlerts, energy, reports, backup, performance
        case systemFeatures
        #if os(iOS)
        case appleWatch = "watch"
        #endif
    }

    var body: some View {
        FleetSettingsList {
            FleetSettingsSection(
                surface: nil,
                contentInsets: EdgeInsets(),
                listRowInsets: EdgeInsets()
            ) {
                settingsHero
            }
            FleetSettingsSection(
                surface: nil,
                contentInsets: EdgeInsets(),
                listRowInsets: EdgeInsets()
            ) {
                dashboardSection
            }
            preferencesSection
            if notificationsExpanded {
                FleetNotificationSettingsSections(
                    preferences: store.preferences,
                    onPreviewCelebration: onPreviewCelebration
                )
            }
            alertsSection
            deviceFeaturesSection
            fleetToolsSection
            exploreSection
            FleetSettingsSection("Diagnostics") {
                settingsEntry(.performance, title: "Frame pacing", subtitle: "Local callback FPS and timing by screen.",
                              symbol: "speedometer", tint: .gray)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("App settings page")
        .accessibilityIdentifier("monitoring.settings.page")
        .fleetFont(.body)
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .fleetAppNavigation { $0.navigationTitle("App settings") }
        // The hero already names the page, so the bar title stays inline rather than repeating a
        // second large "Settings" heading.
        .navigationBarTitleDisplayMode(.inline)
        .fleetAppNavigation { $0.navigationDestination(for: Destination.self, destination: destinationView) }
        .fleetAppNavigation { base in
            base.toolbar {
                if !standalonePage && !guidedEssentials {
                    ToolbarItem(placement: FleetToolbarLocation.trailing) {
                        Button("Done") {
                            dismiss()
                        }
                        .fleetToolbarButton()
                        .accessibilityIdentifier("monitoring.settings.done")
                    }
                    .fleetUnadornedToolbarBackground()
                }
            }
        }
        .fleetPerformanceScreen("App settings")
        .fleetDismissPresentationsOnNavigation { showingFeatureTour = false }
        .fleetPagePresentation(isPresented: $showingFeatureTour, onDismiss: {
            store.preferences.hasSeenFeatureTour = true
        }, content: {
            FleetPageNavigationStack {
                FleetTourView(dontShowAgain: Binding(
                    get: { store.preferences.suppressFeatureTour },
                    set: { store.preferences.suppressFeatureTour = $0 }
                ), onPreviewCelebration: onPreviewCelebration, showsEssentialsWalkthrough: offersEssentialsWalkthrough)
            }
            .fleetPageSheet()
        })
    }

    private var dashboardSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            Label("Dashboard view", systemImage: "rectangle.2.swap")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityAddTraits(.isHeader)
            FleetMinerDetailGrid(maximumColumns: dynamicTypeSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 125, spacing: 10) {
                ForEach(FleetPreferences.DashboardMode.allCases) { mode in
                    dashboardChoice(mode)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Dashboard view")
            .accessibilityIdentifier("settings.dashboardView")
            .fleetTourTarget("guide.dashboardView")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 18)
    }

    private func dashboardChoice(_ mode: FleetPreferences.DashboardMode) -> some View {
        let selected = mode == store.preferences.dashboardMode
        let shape = RoundedRectangle(cornerRadius: 13)
        return Button {
            if !selected { store.preferences.dashboardMode = mode }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(mode.title)
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                    Spacer(minLength: 0)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .fleetFont(.caption, weight: .semibold)
                            .foregroundStyle(FleetTheme.accent)
                            .accessibilityHidden(true)
                    }
                }
                Text(mode == .essentials ? "Readings and quick controls" : "Comparisons and advanced tools")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .topLeading)
            .background(selected ? FleetTheme.accent.opacity(0.09) : FleetTheme.canvas, in: shape)
            .overlay { shape.strokeBorder(selected ? FleetTheme.accent.opacity(0.6) : FleetTheme.separator).allowsHitTesting(false) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .fleetPointerHover()
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("settings.dashboardView.\(mode.rawValue)")
    }

    private var preferencesSection: some View {
        FleetSettingsSection("Preferences") {
            settingsEntry(.fleet, title: "Fleet", subtitle: "Appearance, miner order and live readings.",
                          symbol: "square.grid.2x2", tint: .amber)
                .fleetTourTarget("guide.preferencesEntry")
            Button {
                notificationsExpanded.toggle()
            } label: {
                HStack {
                    MonitoringDestinationLabel(
                        title: "Notifications and banners", subtitle: "Alert choices and record popups.",
                        symbol: "bell.badge.fill", tint: .pink
                    )
                    Image(systemName: notificationsExpanded ? "chevron.up" : "chevron.down")
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(notificationsExpanded ? "Expanded" : "Collapsed")
            .fleetSettingsNavigationRow()
            .accessibilityIdentifier("monitoring.notifications")
            .fleetTourTarget("guide.notificationsEntry")
        }
        .fleetSettingsSectionIdentifier("monitoring.preferencesGroup")
    }

    private var alertsSection: some View {
        FleetSettingsSection("Alerts & achievements") {
            settingsEntry(.temperatureAlerts, title: "Temperature alerts", subtitle: "Opt-in thresholds for each real miner.",
                          symbol: "thermometer.high", tint: .pink)
            settingsEntry(.powerAlerts, title: "Power alerts", subtitle: "High-wattage warnings and recovery notices.",
                          symbol: "bolt.trianglebadge.exclamationmark", tint: .orange)
            settingsEntry(.achievements, title: "Mining achievements", subtitle: "Block finds and best share milestones.",
                          symbol: "trophy.fill", tint: .orange)
        }
        .fleetSettingsSectionIdentifier("monitoring.alertsGroup")
    }

    @ViewBuilder
    private var deviceFeaturesSection: some View {
        #if os(macOS)
        FleetSettingsSection("Apple integrations") {
            settingsEntry(.widgets, title: "Widgets", subtitle: "Widget preview and Mac menu bar settings.",
                          symbol: "rectangle.3.group", tint: .blue)
            settingsEntry(.liveActivity, title: "Live Activity", subtitle: "Lock Screen preview and Mac fleet status.",
                          symbol: "waveform.path", tint: .green)
            settingsEntry(.systemFeatures, title: "Shortcuts & Controls", subtitle: "Open Shortcuts and review confirmed miner actions.",
                          symbol: "square.stack.3d.up", tint: .indigo)
        }
        .fleetSectionFullWidth()
        #else
        FleetSettingsSection("Across \(FleetDeviceCopy.current.systemName)") {
            settingsEntry(.widgets, title: "Widgets", subtitle: "Saved readings on your Home and Lock Screens.",
                          symbol: "rectangle.3.group", tint: .blue)
            settingsEntry(.liveActivity, title: "Live Activity", subtitle: "A Lock Screen overview while Hash Fleet is open.",
                          symbol: "waveform.path", tint: .green)
            settingsEntry(.appleWatch, title: "Apple Watch", subtitle: "Independent readings, even with your phone off.",
                          symbol: "applewatch", tint: .gray)
            settingsEntry(.systemFeatures, title: "Shortcuts & Controls", subtitle: "Siri actions and confirmed miner controls.",
                          symbol: "square.stack.3d.up", tint: .indigo)
        }
        #endif
    }

    private var fleetToolsSection: some View {
        FleetSettingsSection("Fleet tools", footer: Self.toolsNote) {
            settingsEntry(.energy, title: "Electricity estimates", subtitle: "Project running costs from measured power.",
                          symbol: "bolt.fill", tint: .yellow)
                .fleetTourTarget("guide.energyEntry")
            settingsEntry(.reports, title: "Fleet reports", subtitle: "Private snapshot reports in PDF or CSV.",
                          symbol: "doc.text.fill", tint: .green)
                .fleetTourTarget("guide.reportEntry")
            settingsEntry(.backup, title: "Fleet backup", subtitle: "Export addresses and preview a safe restore.",
                          symbol: "arrow.triangle.2.circlepath", tint: .teal)
        }
    }

    private var exploreSection: some View {
        FleetSettingsSection("Explore", footer: "Exit the pool icon demo to return to your fleet.") {
            featureTourEntry
                .fleetSettingsNavigationRow()
                .accessibilityIdentifier("monitoring.featureTour")
            Button {
                store.loadPoolIconDemo()
                showPoolIconDemo?()
            } label: {
                MonitoringDestinationLabel(
                    title: "Pool icon demo", subtitle: "Mock miners for each supported pool and coin.",
                    symbol: "sparkles", tint: .pink
                )
            }
            .buttonStyle(.plain)
            .fleetSettingsNavigationRow()
            .accessibilityIdentifier("monitoring.poolIconDemo")
        }
    }

    private func settingsEntry(
        _ destination: Destination, title: String, subtitle: String, symbol: String,
        tint: FleetSidebarTileTint
    ) -> some View {
        settingsLink(destination) {
            HStack(spacing: 8) {
                MonitoringDestinationLabel(title: title, subtitle: subtitle, symbol: symbol, tint: tint)
                #if os(macOS)
                Image(systemName: "chevron.right")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
                #endif
            }
            .contentShape(Rectangle())
        }
        .fleetSettingsNavigationRow()
        .accessibilityIdentifier("monitoring.\(destination.rawValue)")
    }

    @ViewBuilder
    private var featureTourEntry: some View {
        #if os(macOS)
        if usesWorkspacePath {
            NavigationLink(value: FleetTourRoute()) { featureTourLabel }
        } else {
            Button { showingFeatureTour = true } label: { featureTourLabel }
                .buttonStyle(.plain)
        }
        #else
        Button { showingFeatureTour = true } label: { featureTourLabel }
            .buttonStyle(.plain)
        #endif
    }

    private var featureTourLabel: some View {
        MonitoringDestinationLabel(
            title: offersEssentialsWalkthrough ? "Essentials walkthrough" : "Feature tour",
            subtitle: offersEssentialsWalkthrough
                ? "Practice with sample miners. Skip or replay anytime."
                : "A guided walkthrough. Skip or replay anytime.",
            symbol: "sparkles",
            tint: .indigo
        )
    }

    private var offersEssentialsWalkthrough: Bool {
        #if os(iOS)
        NumberFirstPreview.usesLivePhoneLayouts && horizontalSizeClass == .compact
            && !store.isDemo && store.preferences.dashboardMode == .essentials
        #else
        false
        #endif
    }

    /// A value push above a view-backed Settings presentation can replace that
    /// presentation instead of extending it. Keep the original links there and
    /// use path-owned values only for the direct split-workspace root.
    @ViewBuilder
    private func settingsLink<Label: View>(
        _ destination: Destination,
        @ViewBuilder label: () -> Label
    ) -> some View {
        if usesWorkspacePath {
            NavigationLink(value: destination, label: label)
        } else {
            NavigationLink {
                destinationView(destination)
            } label: {
                label()
            }
        }
    }

    /// Register once outside the lazy settings rows. Workspace-owned value
    /// routes pop when the sidebar reselects App settings.
    @ViewBuilder
    private func destinationView(_ destination: Destination) -> some View {
        switch destination {
        case .fleet:
            FleetPreferencesView(
                preferences: store.preferences,
                store: store,
                onPreviewCelebration: onPreviewCelebration
            )
        case .achievements:
            MiningAchievementsView(devices: store.isDemo ? store.savedDevices : store.visibleDevices)
        case .temperatureAlerts:
            FleetTemperatureAlertsView(
                devices: store.isDemo ? store.savedDevices : store.visibleDevices,
                preferences: store.temperatureAlerts,
                isDemo: store.isDemo
            )
        case .powerAlerts:
            FleetPowerAlertsView(
                devices: store.isDemo ? store.savedDevices : store.visibleDevices,
                preferences: store.powerAlerts,
                isDemo: store.isDemo
            )
        case .energy:
            FleetEnergyView(store: store)
        case .reports:
            FleetReportView(store: store)
        case .backup:
            FleetBackupView(store: store)
        case .performance:
            FleetPerformanceSettingsView()
        case .widgets:
            FleetWidgetSettingsPage(store: store, coordinator: coordinator)
        case .liveActivity:
            FleetLiveActivitySettingsPage(store: store, coordinator: coordinator)
        case .systemFeatures:
            FleetSystemFeaturesView(sharesSavedReadings: coordinator.sharesWithWidgets)
        #if os(iOS)
        case .appleWatch:
            FleetWatchSettingsPage(store: store)
        #endif
        }
    }

    private static var toolsNote: String {
        #if os(macOS)
        "Local tools only. Estimates are not metered bills. Alerts require Hash Fleet to be running and never change miner settings."
        #else
        "Local tools only. Estimates are not metered bills. Alerts depend on \(FleetDeviceCopy.current.systemName) and never change miner settings."
        #endif
    }

    private var settingsHero: some View {
        let shape = RoundedRectangle(cornerRadius: 22)
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("App settings")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                    .tracking(-0.7)
                    .foregroundStyle(FleetTheme.ink)
                Text("Customize your dashboard, alerts, and fleet tools.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            FleetBrandMark(size: FleetLayout.isMac ? 64 : 52)
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("monitoring.hero")
    }
}

struct MonitoringDestinationLabel: View {
    let title: String
    let subtitle: String
    let symbol: String
    /// Same colored tiles as the sidebar, so a destination looks the same everywhere.
    var tint: FleetSidebarTileTint = .amber

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(tint.color.gradient, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fleetFont(.headline).foregroundStyle(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle).fleetFont(.subheadline).foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#Preview("Settings") {
    let defaults = UserDefaults(suiteName: "app.hashfleet.settings-preview")!
    let store = FleetStore(defaults: defaults)
    let coordinator = FleetGlanceCoordinator(defaults: defaults, isTesting: true)
    return NavigationStack { MonitoringSettingsView(store: store, coordinator: coordinator) }
}

private struct MonitoringSettingsListStyle: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
#if os(macOS)
        content.listStyle(.inset)
#else
        content.listStyle(.insetGrouped)
#endif
    }
}
