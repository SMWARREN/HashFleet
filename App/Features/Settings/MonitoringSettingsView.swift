#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

struct MonitoringSettingsView: View {
    let store: FleetStore
    #if HASHFLEET_DESKTOP_ADAPTER
    let onOpenDestination: @MainActor @Sendable (FleetSidebarDestination) -> Void
    let onOpenFramePacing: @MainActor @Sendable () -> Void
    let onOpenFleetActivity: @MainActor @Sendable () -> Void
    let onOpenTemperatureAlerts: @MainActor @Sendable () -> Void
    let onOpenPowerAlerts: @MainActor @Sendable () -> Void
    let showPoolIconDemo: @MainActor @Sendable () -> Void
    var onOpenFeatureTour: (@MainActor @Sendable (Bool) -> Void)? = nil
    var onOpenGuidedNotifications: (@MainActor @Sendable () -> Void)? = nil
    /// Explicit host authorization for app-local alert choices. False for the default offline host.
    var allowsLocalNotificationPreferences = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.fleetGuidedDemo) private var isGuided
    @State private var notificationsExpanded = false
    #else
    @Environment(\.fleetGuidedEssentials) private var guidedEssentials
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
    #endif

    private enum Destination: String, Hashable {
        case fleet, widgets, liveActivity, achievements, temperatureAlerts, powerAlerts, energy, reports, backup, performance
        case systemFeatures
        #if os(iOS)
        case appleWatch = "watch"
        #endif

        #if HASHFLEET_DESKTOP_ADAPTER
        case fleetActivity

        var desktopRoute: FleetSidebarDestination? {
            switch self {
            case .fleet: .preferences
            case .achievements: .achievements
            case .energy: .energy
            case .reports: .reports
            case .backup: .backup
            default: nil
            }
        }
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
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopSettingsPair {
                preferencesSection
            } second: {
                alertsSection
            }
            if isGuided, store.isGuidedDemo {
                FleetNotificationSettingsLessonSections(isGuidedLesson: true)
            } else if notificationsExpanded, allowsLocalNotificationPreferences {
                FleetNotificationSettingsDesktopSections(store: store)
            }
            #else
            preferencesSection
            if notificationsExpanded {
                FleetNotificationSettingsSections(
                    preferences: store.preferences,
                    onPreviewCelebration: onPreviewCelebration
                )
            }
            alertsSection
            #endif
            deviceFeaturesSection
            fleetToolsSection
            exploreSection
            FleetSettingsSection("Diagnostics") {
                settingsEntry(.performance, title: "Frame pacing", subtitle: "Local callback FPS and timing by screen.",
                              symbol: "speedometer", tint: .gray)
            }
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .background(FleetTheme.canvas)
        .fleetOverviewID("monitoring.settings.page")
        #else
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
        #endif
    }

    private var dashboardSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            #if HASHFLEET_DESKTOP_ADAPTER
            HStack(spacing: 8) {
                FleetOverviewGlyph(kind: .columns)
                Text("Dashboard view").fleetFont(.headline).fleetOverviewInk(FleetTheme.ink)
                    .fleetOverviewID("settings.dashboardView.title", heading: true)
            }
            DesktopAdaptiveGrid(FleetPreferences.DashboardMode.allCases, minimumWidth: 125,
                                columnSpacing: 10, rowSpacing: 10, maximumColumns: 2) { mode in
                dashboardChoice(mode)
            }
            .fleetOverviewID("settings.dashboardView")
            .fleetTourTarget("guide.dashboardView")
            #else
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
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 18)
    }

    private func dashboardChoice(_ mode: FleetPreferences.DashboardMode) -> some View {
        let selected = mode == store.preferences.dashboardMode
        let summary = mode == .essentials ? "Readings and quick controls" : "Comparisons and advanced tools"
        #if !HASHFLEET_DESKTOP_ADAPTER
        let shape = RoundedRectangle(cornerRadius: 13)
        #endif
        return Button {
            if !selected { store.preferences.dashboardMode = mode }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                #if HASHFLEET_DESKTOP_ADAPTER
                HStack(spacing: 5) {
                    Text(mode.title).fleetFont(.subheadline, weight: .semibold).fleetOverviewInk(FleetTheme.ink)
                    Spacer(minLength: 0)
                    if selected { FleetOverviewGlyph(kind: .check, tint: FleetTheme.accent) }
                }
                #else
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
                #endif
                Text(summary)
                    .fleetFont(.caption)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .topLeading)
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetCard(padding: 0, fill: selected ? FleetTheme.accent.opacity(0.09) : FleetTheme.canvas,
                       border: selected ? FleetTheme.accent.opacity(0.6) : FleetTheme.separator, cornerRadius: 13)
            #else
            .background(selected ? FleetTheme.accent.opacity(0.09) : FleetTheme.canvas, in: shape)
            .overlay { shape.strokeBorder(selected ? FleetTheme.accent.opacity(0.6) : FleetTheme.separator).allowsHitTesting(false) }
            .contentShape(shape)
            #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .desktopSidebarControl(mode.title, id: "settings.dashboardView.\(mode.rawValue)",
                               help: summary, status: selected ? "Selected" : "")
        .buttonStyle(.plain)
        #else
        .buttonStyle(.plain)
        .fleetPointerHover()
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("settings.dashboardView.\(mode.rawValue)")
        #endif
    }

    private var preferencesSection: some View {
        FleetSettingsSection("Preferences") {
            let fleetEntry = settingsEntry(.fleet, title: "Fleet", subtitle: "Appearance, miner order and live readings.",
                                           symbol: "square.grid.2x2", tint: .amber)
            fleetEntry.fleetTourTarget("guide.preferencesEntry")
            #if HASHFLEET_DESKTOP_ADAPTER
            if isGuided, store.isGuidedDemo, let onOpenGuidedNotifications {
                Button(action: onOpenGuidedNotifications) {
                    MonitoringDestinationLabel(title: "Notifications and banners", subtitle: "Alert choices and record popups.",
                                               symbol: "bell.badge.fill", tint: .pink)
                }
                .desktopSidebarControl("Notifications and banners", id: "monitoring.notifications")
                .fleetSettingsNavigationRow()
                .fleetTourTarget("guide.notificationsEntry")
            } else if allowsLocalNotificationPreferences {
                Button {
                    notificationsExpanded.toggle()
                } label: {
                    HStack(spacing: 8) {
                        MonitoringDestinationLabel(title: "Notifications and banners",
                            subtitle: "Alert choices and record popups.", symbol: "bell.badge.fill", tint: .pink)
                        Spacer(minLength: 0)
                        FleetOverviewGlyph(kind: notificationsExpanded ? .up : .down,
                                           tint: FleetTheme.secondary)
                    }
                }
                .desktopSidebarControl("Notifications and banners", id: "monitoring.notifications",
                    help: "Alert choices and record popups.")
                .fleetSettingsNavigationRow()
                .fleetTourTarget("guide.notificationsEntry")
            } else {
                unavailableSettingsItem("Notifications and banners", "Windows notifications are not available yet.",
                                        id: "monitoring.notificationsUnavailable", symbol: "bell.badge.fill", tint: .pink)
            }
            #else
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
            #endif
        }
        .fleetSettingsSectionIdentifier("monitoring.preferencesGroup")
    }

    private var alertsSection: some View {
        FleetSettingsSection("Alerts & achievements") {
            #if HASHFLEET_DESKTOP_ADAPTER
            settingsEntry(.fleetActivity, title: "Fleet activity", subtitle: "Session bests and recent alerts recorded by Hash Fleet.",
                          symbol: "bell.badge", tint: .orange)
            settingsEntry(.temperatureAlerts, title: "Temperature alerts", subtitle: "App-local temperature thresholds for each miner.",
                          symbol: "thermometer.high", tint: .pink)
            settingsEntry(.powerAlerts, title: "Power alerts", subtitle: "App-local wattage thresholds for each miner.",
                          symbol: "bolt.trianglebadge.exclamationmark", tint: .orange)
            #else
            settingsEntry(.temperatureAlerts, title: "Temperature alerts", subtitle: "Opt-in thresholds for each real miner.",
                          symbol: "thermometer.high", tint: .pink)
            settingsEntry(.powerAlerts, title: "Power alerts", subtitle: "High-wattage warnings and recovery notices.",
                          symbol: "bolt.trianglebadge.exclamationmark", tint: .orange)
            #endif
            settingsEntry(.achievements, title: "Mining achievements", subtitle: "Block finds and best share milestones.",
                          symbol: "trophy.fill", tint: .orange)
        }
        .fleetSettingsSectionIdentifier("monitoring.alertsGroup")
    }

    @ViewBuilder
    private var deviceFeaturesSection: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        FleetSettingsSection("System integrations") {
            unavailableSettingsItem("Widgets, tray and shortcuts", "Native Windows integrations are not available yet.",
                                    id: "monitoring.systemIntegrationsUnavailable", symbol: "square.grid.2x2", tint: .blue)
        }
        #elseif os(macOS)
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
            let energyEntry = settingsEntry(.energy, title: "Electricity estimates", subtitle: "Project running costs from measured power.",
                                            symbol: "bolt.fill", tint: .yellow)
            let reportEntry = settingsEntry(.reports, title: "Fleet reports", subtitle: "Private snapshot reports in PDF or CSV.",
                                            symbol: "doc.text.fill", tint: .green)
            energyEntry.fleetTourTarget("guide.energyEntry")
            reportEntry.fleetTourTarget("guide.reportEntry")
            settingsEntry(.backup, title: "Fleet backup", subtitle: "Export addresses and preview a safe restore.",
                          symbol: "arrow.triangle.2.circlepath", tint: .teal)
        }
    }

    private var exploreSection: some View {
        FleetSettingsSection("Explore", footer: "Exit the pool icon demo to return to your fleet.") {
            #if HASHFLEET_DESKTOP_ADAPTER
            if !isGuided, !store.isGuidedDemo, let onOpenFeatureTour {
                let essentials = offersEssentialsWalkthrough
                let title = featureTourTitle(essentials: essentials)
                Button { onOpenFeatureTour(essentials) } label: { featureTourLabel }
                    .desktopSidebarControl(title, id: "monitoring.featureTour", help: featureTourSubtitle(essentials: essentials))
                    .fleetSettingsNavigationRow()
            }
            #else
            featureTourEntry
                .fleetSettingsNavigationRow()
                .accessibilityIdentifier("monitoring.featureTour")
            #endif
            Button {
                store.loadPoolIconDemo()
                #if HASHFLEET_DESKTOP_ADAPTER
                showPoolIconDemo()
                #else
                showPoolIconDemo?()
                #endif
            } label: {
                MonitoringDestinationLabel(
                    title: "Pool icon demo", subtitle: "Mock miners for each supported pool and coin.",
                    symbol: "sparkles", tint: .pink
                )
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .desktopSidebarControl("Pool icon demo", id: "monitoring.poolIconDemo")
            .fleetSettingsNavigationRow()
            #else
            .buttonStyle(.plain)
            .fleetSettingsNavigationRow()
            .accessibilityIdentifier("monitoring.poolIconDemo")
            #endif
        }
    }

    @ViewBuilder private func settingsEntry(
        _ destination: Destination, title: String, subtitle: String, symbol: String,
        tint: FleetSidebarTileTint
    ) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        if let action = desktopAction(for: destination) {
            Button(action: action) {
                HStack(spacing: 8) {
                    MonitoringDestinationLabel(title: title, subtitle: subtitle, symbol: symbol, tint: tint)
                    DesktopMinerCardGlyph(symbol: "chevron.forward").fill(FleetTheme.secondary)
                        .frame(width: 12, height: 12).desktopDecorativeArtwork()
                }
            }
            .desktopSidebarControl(title, id: "monitoring.\(destination.rawValue)", help: subtitle)
            .fleetSettingsNavigationRow()
        } else {
            unavailableSettingsItem(title, "Not available on Windows yet.", id: "monitoring.\(destination.rawValue)Unavailable",
                                    symbol: symbol, tint: tint)
        }
        #else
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
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private func desktopAction(for destination: Destination) -> (@MainActor @Sendable () -> Void)? {
        if destination == .performance { return onOpenFramePacing }
        if destination == .fleetActivity { return onOpenFleetActivity }
        if destination == .temperatureAlerts { return onOpenTemperatureAlerts }
        if destination == .powerAlerts { return onOpenPowerAlerts }
        guard let route = destination.desktopRoute else { return nil }
        return { onOpenDestination(route) }
    }

    private func unavailableSettingsItem(_ title: String, _ note: String, id: String,
                                         symbol: String, tint: FleetSidebarTileTint) -> some View {
        FleetSettingsRow {
            MonitoringDestinationLabel(title: title, subtitle: note, symbol: symbol, tint: tint,
                                       unavailableID: id)
        }
    }
    #else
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
    #endif

    private func featureTourTitle(essentials: Bool) -> String {
        essentials ? "Essentials walkthrough" : "Feature tour"
    }

    private func featureTourSubtitle(essentials: Bool) -> String {
        essentials ? "Practice with sample miners. Skip or replay anytime." : "A guided walkthrough. Skip or replay anytime."
    }

    private var featureTourLabel: some View {
        MonitoringDestinationLabel(
            title: featureTourTitle(essentials: offersEssentialsWalkthrough),
            subtitle: featureTourSubtitle(essentials: offersEssentialsWalkthrough),
            symbol: "sparkles",
            tint: .indigo
        )
    }

    private var offersEssentialsWalkthrough: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        store.preferences.dashboardMode == .essentials
        #elseif os(iOS)
        NumberFirstPreview.usesLivePhoneLayouts && horizontalSizeClass == .compact
            && !store.isDemo && store.preferences.dashboardMode == .essentials
        #else
        false
        #endif
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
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
    #endif

    private static var toolsNote: String {
        #if HASHFLEET_DESKTOP_ADAPTER
        "Local tools only. Estimates are not metered bills."
        #elseif os(macOS)
        "Local tools only. Estimates are not metered bills. Alerts require Hash Fleet to be running and never change miner settings."
        #else
        "Local tools only. Estimates are not metered bills. Alerts depend on \(FleetDeviceCopy.current.systemName) and never change miner settings."
        #endif
    }

    @ViewBuilder private var settingsHero: some View {
        #if !HASHFLEET_DESKTOP_ADAPTER
        let shape = RoundedRectangle(cornerRadius: 22)
        #endif
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("App settings")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .tracking(-0.7)
                    #endif
                    .fleetOverviewInk(FleetTheme.ink)
                Text("Customize your dashboard, alerts, and fleet tools.")
                    .fleetFont(.subheadline)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopBundledArtwork(resource: colorScheme == .dark ? "HashFleetBrandOnDark" : "HashFleetBrand",
                                  width: 64, height: 64)
                .cornerRadius(14)
            #else
            FleetBrandMark(size: FleetLayout.isMac ? 64 : 52)
            #endif
        }
        .padding(FleetLayout.isMac ? 20 : 16)
        #if HASHFLEET_DESKTOP_ADAPTER
        .background { FleetWelcomeLighting(placement: .wideHero) }
        .fleetOverviewID("monitoring.hero", heading: true)
        #else
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("monitoring.hero")
        #endif
    }
}

struct MonitoringDestinationLabel: View {
    let title: String
    let subtitle: String
    let symbol: String
    /// Same colored tiles as the sidebar, so a destination looks the same everywhere.
    var tint: FleetSidebarTileTint = .amber
    #if HASHFLEET_DESKTOP_ADAPTER
    var unavailableID: String?
    #endif

    private var subtitleLabel: some View {
        Text(subtitle).fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    var body: some View {
        HStack(spacing: 14) {
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetSidebarIconTile(style: FleetSidebarIconStyle(symbol: symbol, tint: tint), size: 42)
            #else
            Image(systemName: symbol)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(tint.color.gradient, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
            #endif
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fleetFont(.headline).fleetOverviewInk(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                #if HASHFLEET_DESKTOP_ADAPTER
                if let unavailableID {
                    Text(subtitle).desktopTextAccessibility(id: unavailableID, spokenText: "\(title), \(subtitle)")
                        .fleetFont(.subheadline).fleetOverviewInk(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    subtitleLabel
                }
                #else
                subtitleLabel
                #endif
            }
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        #endif
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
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
#endif
