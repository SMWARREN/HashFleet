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
    var onOpenFeatureTour: (@MainActor @Sendable (Bool) -> Void)?
    var onOpenGuidedNotifications: (@MainActor @Sendable () -> Void)?
    /// Explicit host authorization for app-local alert choices. False for the default offline host.
    var allowsLocalNotificationPreferences = false
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.fleetGuidedDemo) var isGuided
    @State var notificationsExpanded = false
    #else
    @Environment(\.fleetGuidedEssentials) var guidedEssentials
    @Bindable var coordinator: FleetGlanceCoordinator
    /// Only the split workspace root owns a bound path. A Settings page pushed
    /// by presentation binding must retain view-based links above that root.
    var usesWorkspacePath = false
    // Keep the existing pool-demo closure last for trailing-closure call sites.
    var onPreviewCelebration: ((FleetCelebration.Kind) -> Void)?
    var showPoolIconDemo: (() -> Void)?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fleetStandalonePage) private var standalonePage
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif
    @State var showingFeatureTour = false
    @State var notificationsExpanded = false
    #endif

    enum Destination: String, Hashable {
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

    @ViewBuilder func settingsEntry(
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

    func unavailableSettingsItem(
        _ title: String, _ note: String, id: String,
        symbol: String, tint: FleetSidebarTileTint
    ) -> some View {
        FleetSettingsRow {
            MonitoringDestinationLabel(title: title, subtitle: note, symbol: symbol, tint: tint,
                                       unavailableID: id)
        }
    }
    #else
    @ViewBuilder
    var featureTourEntry: some View {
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

    func featureTourTitle(essentials: Bool) -> String {
        essentials ? "Essentials walkthrough" : "Feature tour"
    }

    func featureTourSubtitle(essentials: Bool) -> String {
        essentials ? "Practice with sample miners. Skip or replay anytime." : "A guided walkthrough. Skip or replay anytime."
    }

    var featureTourLabel: some View {
        MonitoringDestinationLabel(
            title: featureTourTitle(essentials: offersEssentialsWalkthrough),
            subtitle: featureTourSubtitle(essentials: offersEssentialsWalkthrough),
            symbol: "sparkles",
            tint: .indigo
        )
    }

    var offersEssentialsWalkthrough: Bool {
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

    static var toolsNote: String {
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
