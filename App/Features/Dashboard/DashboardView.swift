#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
import LucideSwift
#endif
import HashFleetCore

struct DashboardView: View {
    @Environment(\.fleetGuidedDemo) private var guidedDemo
    @Environment(\.fleetGuidedEssentials) private var guidedEssentials
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var desktopTextScale
    @Environment(\.desktopReduceMotion) var reduceMotion
    @State var macMinerColumns: Int
    @Binding var searchText: String
    var onToggleSidebar: (@MainActor @Sendable () -> Void)?
    var onSelectSidebarDestination: (@MainActor @Sendable (FleetSidebarDestination) -> Void)?
    var requestMinerSettings: (@MainActor @Sendable (MinerDevice, UUID) -> Void)?
    var requestAddMiner: @MainActor @Sendable () -> Void
    var requestMinerActions: @MainActor @Sendable (@escaping @MainActor @Sendable (Bool) -> Void) -> Void
    var allowsSavedHistory: Bool
    var voiceOver: Bool { false }
    #else
    var coordinator: FleetGlanceCoordinator?
    var startupReady: Bool
    var onToggleSidebar: (() -> Void)?
    var onSelectSidebarDestination: ((FleetSidebarDestination) -> Void)?
    @State var showingSettings = false
    @State var showingAbout = false
    @State var showingSupport = false
    @State var showingFeatureTour = false
    @State var showingSideMenu = false
    @State var showingEnergy = false
    @State var showingNetwork = false
    @State var showingReports = false
    @State var showingBackup = false
    @State var selectedMinerRoute: MinerDevice?
    @State var minerToRemove: MinerDevice?
    @State var searchText = ""
    @State var showsSearch = false
    @FocusState var searchIsFocused: Bool
    @State var showingAchievements = false
    @AppStorage(DashboardView.macMinerColumnLimitKey) var macMinerColumns = 0
    @State var minerSettingsRoute: DashboardMinerSettingsRoute?
    @State var minerTuningSessionDevice: MinerDevice?
    @State var minerXMRigControlDevice: MinerDevice?
    @State var pendingPageDestination: DashboardPageDestination?
    @State private var appearanceToggle = 0
    @State private var reviewDeleteAfterMinerActions = false
    /// Tour previews finish their lesson before showing a celebration. Settings previews and
    /// real notification celebrations preserve the current screen under the app-wide window.
    @State var pendingCelebrationPreview: FleetCelebration.Kind?
    @Namespace var minerTransitionNamespace
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) var voiceOver
    @Environment(\.scenePhase) private var scenePhase
    #endif

    let store: FleetStore
    let insights: MiningInsightsStore
    @State var showingAddMiner = false
    @State var showsFleetDetails = false
    @State var minerExpansion: [UUID: Bool] = [:]
    @State var numberFirstCompactCards = true
    #if !HASHFLEET_DESKTOP_ADAPTER
    @State var confirmingDeleteAll = false
    @State var showingMinerActions = false
    #endif
    private static let macMinerColumnLimitKey = "dashboard.responsiveColumnLimit"

    #if !os(macOS)
    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.horizontalSizeClass) var horizontalSizeClass
    #endif
    #endif
    var usesCompactHorizontalLayout: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER || os(macOS)
        false
        #else
        horizontalSizeClass == .compact
        #endif
    }
    var dashboardMode: FleetPreferences.DashboardMode { guidedDemo && !guidedEssentials ? .full : store.preferences.dashboardMode }

    var usesDemoDashboardPresentation: Bool { store.isDemo && !store.isPoolIconDemo && !guidedDemo && !NumberFirstPreview.overview }

    /// Live and sample fleets use the same compact phone layout.
    var usesNumberFirstOverview: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER || os(macOS)
        !store.isPoolIconDemo && (!guidedDemo || guidedEssentials)
        #else
        (guidedEssentials || NumberFirstPreview.usesLivePhoneLayouts || NumberFirstPreview.overview)
            && !store.isPoolIconDemo && (!guidedDemo || guidedEssentials) && usesCompactHorizontalLayout
        #endif
    }

    var overviewUsesLargeText: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        desktopTextScale >= FleetTypography.expandedTextScale
        #else
        overviewTypeSize.isAccessibilitySize
        #endif
    }

    var prefersStackedMinerActions: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        overviewUsesLargeText
        #else
        overviewTypeSize >= .xxxLarge
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    init(
        store: FleetStore,
        insights: MiningInsightsStore,
        searchText: Binding<String>,
        onSelectSidebarDestination: @escaping @MainActor @Sendable (FleetSidebarDestination) -> Void,
        requestAddMiner: @escaping @MainActor @Sendable () -> Void,
        requestMinerActions: @escaping @MainActor @Sendable (@escaping @MainActor @Sendable (Bool) -> Void) -> Void,
        requestMinerSettings: (@MainActor @Sendable (MinerDevice, UUID) -> Void)? = nil,
        allowsSavedHistory: Bool = false
    ) {
        self.store = store
        self.insights = insights
        _searchText = searchText
        self.onSelectSidebarDestination = onSelectSidebarDestination
        self.requestAddMiner = requestAddMiner
        self.requestMinerActions = requestMinerActions
        self.requestMinerSettings = requestMinerSettings
        self.allowsSavedHistory = allowsSavedHistory
        _macMinerColumns = State(wrappedValue: store.defaults.integer(forKey: Self.macMinerColumnLimitKey))
    }
    #else
    /// Use the same size for overview text and for layout branches in DashboardView itself.
    var overviewTypeSize: DynamicTypeSize {
        usesNumberFirstOverview && store.isDemo && !usesDemoDashboardPresentation ? min(dynamicTypeSize, .xLarge) : dynamicTypeSize
    }

    init(
        store: FleetStore,
        insights: MiningInsightsStore = MiningInsightsStore(),
        coordinator: FleetGlanceCoordinator? = nil,
        startupReady: Bool = true,
        onToggleSidebar: (() -> Void)? = nil,
        onSelectSidebarDestination: ((FleetSidebarDestination) -> Void)? = nil
    ) {
        self.store = store
        self.insights = insights
        self.coordinator = coordinator
        self.startupReady = startupReady
        self.onToggleSidebar = onToggleSidebar
        self.onSelectSidebarDestination = onSelectSidebarDestination
        _macMinerColumns = AppStorage(wrappedValue: 0, Self.macMinerColumnLimitKey, store: store.defaults)
    }

    #if DEBUG
    /// Seeds presentation state for offline evaluation. Production code never calls this.
    init(
        store: FleetStore,
        insights: MiningInsightsStore,
        startupReady: Bool,
        onToggleSidebar: (() -> Void)? = nil,
        onSelectSidebarDestination: ((FleetSidebarDestination) -> Void)? = nil,
        seededRemoval: MinerDevice? = nil,
        seededTuningDevice: MinerDevice? = nil,
        seededXMRigDevice: MinerDevice? = nil,
        seededSettings: DashboardMinerSettingsRoute? = nil,
        showingAddMiner: Bool = false,
        showingSettings: Bool = false,
        showingSupport: Bool = false,
        showingAbout: Bool = false,
        showsSearch: Bool = false,
        searchText: String = ""
    ) {
        self.store = store
        self.insights = insights
        self.startupReady = startupReady
        self.onToggleSidebar = onToggleSidebar
        self.onSelectSidebarDestination = onSelectSidebarDestination
        _macMinerColumns = AppStorage(wrappedValue: 0, Self.macMinerColumnLimitKey, store: store.defaults)
        _minerToRemove = State(initialValue: seededRemoval)
        _minerTuningSessionDevice = State(initialValue: seededTuningDevice)
        _minerXMRigControlDevice = State(initialValue: seededXMRigDevice)
        _minerSettingsRoute = State(initialValue: seededSettings)
        _showingAddMiner = State(initialValue: showingAddMiner)
        _showingSettings = State(initialValue: showingSettings)
        _showingSupport = State(initialValue: showingSupport)
        _showingAbout = State(initialValue: showingAbout)
        _showsSearch = State(initialValue: showsSearch)
        _searchText = State(initialValue: searchText)
    }
    #endif
    #endif

    var body: some View {
        GeometryReader { viewport in
            ScrollView {
                #if HASHFLEET_DESKTOP_ADAPTER
                // The Mac scroll view reserves a trailing gutter. WinUI overlays its scroll bar.
                let gutter = 12.0
                dashboardContent(viewportWidth: max(0, viewport.size.width - gutter))
                    .padding(.trailing, Int(gutter))
                #else
                dashboardContent(viewportWidth: viewport.size.width)
                    // Bound the compact preview only. Toolbar and presentations stay at the system size.
                    .environment(\.dynamicTypeSize, overviewTypeSize)
                    #endif
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .background { dashboardBackground }
            .foregroundColor(FleetTheme.ink)
            .onChange(of: macMinerColumns) {
                store.defaults.set(macMinerColumns, forKey: Self.macMinerColumnLimitKey)
            }
            .onChange(of: store.preferences.compactCards) { minerExpansion.removeAll() }
            #else
            .id(store.isDemo)
            .id(store.isPoolIconDemo)
            .fleetPauseUpdatesOnScroll(store: store)
            .coordinateSpace(name: "dashboardScroll")
            .background { dashboardBackground }
            .foregroundStyle(FleetTheme.ink)
            .fleetAppNavigation { $0.navigationTitle(FleetLayout.isMac ? "Overview" : "Hash Fleet") }
            .fleetPerformanceScreen("Fleet")
            .sheet(isPresented: $confirmingDeleteAll) {
                FleetDeleteAllConfirmation(store: store)
            }
            .sheet(isPresented: $showingMinerActions, onDismiss: finishMinerActions) {
                DashboardMinerActionsSheet(store: store, onSetExpanded: setMinerCardsExpanded) {
                    reviewDeleteAfterMinerActions = true
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .accessibilityAction(named: Text("Find a miner")) {
                showsSearch = true
                searchIsFocused = true
            }
            #if os(macOS)
            .fleetWindowToolbarChrome()
            #else
            .toolbarBackground(FleetTheme.canvas, for: FleetToolbarLocation.bar)
            #endif
            .toolbar { if !guidedDemo { dashboardToolbar } }
            .tint(FleetTheme.accent)
            .fleetDismissPresentationsOnNavigation {
                pendingCelebrationPreview = nil
                showingAddMiner = false
                showingSettings = false
                showingAbout = false
                showingSupport = false
                showingFeatureTour = false
                showingSideMenu = false
                confirmingDeleteAll = false
                dismissMinerActions()
                showingEnergy = false
                showingNetwork = false
                showingReports = false
                showingBackup = false
                showingAchievements = false
                selectedMinerRoute = nil
                minerSettingsRoute = nil
                minerTuningSessionDevice = nil
                minerXMRigControlDevice = nil
                minerToRemove = nil
                pendingPageDestination = nil
            }
            .refreshable { await refreshDashboard() }
            // All alert presentation and feedback is app-wide, including while sheets are open.
            .fleetPagePresentation(isPresented: $showingAddMiner) {
                AddMinerView(store: store, onBulkAddSuccess: { showingAddMiner = false })
                    .fleetPageSheet()
            }
            .fleetPagePresentation(isPresented: $showingAchievements) {
                FleetPageNavigationStack {
                    MiningAchievementsView(devices: FleetReleaseFeatures.visibleDevices(store.isDemo ? store.savedDevices : store.devices))
                }
                .fleetPageSheet()
            }
            .fleetPagePresentation(isPresented: $showingSettings, content: {
                if let coordinator {
                    FleetPageNavigationStack {
                        MonitoringSettingsView(
                            store: store,
                            coordinator: coordinator,
                            onPreviewCelebration: { kind in
                                // The notification window sits above sheets. Keep Settings and
                                // its current scroll position underneath the illustrated popup.
                                FleetCelebrationPreview.request(kind: kind)
                            },
                            showPoolIconDemo: { showingSettings = false }
                        )
                    }
                    .fleetPageSheet()
                }
            })
            .onChange(of: startupReady, initial: true) { _, ready in
                let arguments = ProcessInfo.processInfo.arguments
                let isTesting = arguments.contains("--ui-testing") ||
                    ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
                guard !guidedDemo, ready, !isTesting || arguments.contains("--show-feature-tour"),
                      !store.preferences.shouldOfferDashboardChoice || arguments.contains("--show-feature-tour"),
                      store.preferences.shouldShowFeatureTour else { return }
                showingFeatureTour = true
            }
            .fleetPagePresentation(isPresented: $showingFeatureTour, onDismiss: {
                store.preferences.hasSeenFeatureTour = true
                flushPendingCelebrationPreview()
            }, content: {
                FleetPageNavigationStack {
                    FleetTourView(
                        dontShowAgain: Binding(
                            get: { store.preferences.suppressFeatureTour },
                            set: { store.preferences.suppressFeatureTour = $0 }
                        ),
                        onPreviewCelebration: { kind in
                            // Finish this tour lesson before requesting its celebration preview.
                            // Unlike Settings previews, this intentionally closes the tour.
                            pendingCelebrationPreview = kind
                            showingFeatureTour = false
                        },
                        showsEssentialsWalkthrough: NumberFirstPreview.usesLivePhoneLayouts && usesCompactHorizontalLayout
                            && !store.isDemo && dashboardMode == .essentials
                            && !ProcessInfo.processInfo.arguments.contains("--show-feature-tour")
                    )
                }
                .fleetPageSheet()
            })
            .fleetPagePresentation(isPresented: $showingAbout) {
                FleetPageNavigationStack {
                    AboutView(store: store)
                }
                .fleetPageSheet()
            }
            .fleetPagePresentation(isPresented: $showingSupport) {
                FleetPageNavigationStack { DeveloperSupportView() }
                    .fleetPageSheet()
            }
            .fleetPagePresentation(isPresented: $showingSideMenu) {
                fleetMenu { Task { await refreshDashboard() } }
            }
            .fleetPagePresentation(isPresented: $showingEnergy) {
                FleetPageNavigationStack {
                    FleetEnergyView(store: store)
                }
                .fleetPageSheet()
            }
            .fleetPagePresentation(isPresented: $showingNetwork) {
                FleetPageNavigationStack {
                    NetworkInsightsView(fleet: store, insights: insights)
                }
                .fleetPageSheet()
            }
            .fleetPagePresentation(isPresented: $showingReports) {
                FleetPageNavigationStack {
                    FleetReportView(store: store)
                }
                .fleetPageSheet()
            }
            .fleetPagePresentation(isPresented: $showingBackup) {
                FleetPageNavigationStack {
                    FleetBackupView(store: store)
                }
                .fleetPageSheet()
            }
            .fleetAppNavigation { base in
                base.navigationDestination(item: $selectedMinerRoute) { device in
                    MinerDetailView(
                        device: device,
                        store: store,
                        insights: insights,
                        liveConnectionError: store.liveConnectionErrors[device.id],
                        isLive: store.liveConnectedDeviceIDs.contains(device.id)
                    )
                }
                .navigationDestination(item: $minerTuningSessionDevice) { device in
                    MinerTuningPreviewRoute(device: device, store: store, insights: insights)
                }
                .navigationDestination(item: $minerXMRigControlDevice) { device in
                    XMRigControlView(device: device, store: store)
                }
                .navigationDestination(item: $minerSettingsRoute) { route in
                    // Keep the physical iOS 26 route metadata shallow. The dashboard already erases
                    // its nested miner-card layout for the same runtime, and Pools is the largest
                    // settings destination reached directly from that layout.
                    AnyView(
                        MinerSettingsView(
                            device: route.device,
                            store: store,
                            insights: insights,
                            initialCategory: route.category
                        )
                    )
                }
            }
            .onChange(of: store.preferences.compactCards) { _, _ in
                // An explicit app preference change becomes the new baseline, never a side effect of a card tap.
                minerExpansion.removeAll()
            }
            .sheet(item: $minerToRemove) { device in
                MinerRemoveConfirmation(store: store, device: device)
            }
            #endif
        }
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    func openDesktopMinerActions() {
        requestMinerActions(setMinerCardsExpanded)
    }
    #else
    func dismissMinerActions() {
        reviewDeleteAfterMinerActions = false
        showingMinerActions = false
    }

    private func finishMinerActions() {
        guard reviewDeleteAfterMinerActions else { return }
        reviewDeleteAfterMinerActions = false
        guard !store.isDemo, !store.devices.isEmpty else { return }
        confirmingDeleteAll = true
    }
    #endif

    private func setMinerCardsExpanded(_ expanded: Bool) {
        let update = {
            for device in store.visibleDevices {
                minerExpansion[device.id] = expanded
            }
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        update()
        #else
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2), update)
        #endif
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    @ToolbarContentBuilder
    private var dashboardToolbar: some ToolbarContent {
        #if os(macOS)
        ToolbarItem(placement: .principal) {
            if showsSearch {
                minerSearch
            } else {
                FleetMacToolbarBrand()
            }
        }
        .fleetUnadornedToolbarBackground()
        .fleetPersistentToolbarItem()
        #else
        ToolbarItem(placement: .principal) {
            if showsSearch {
                minerSearch
            } else {
                FleetHeaderTitle(colorScheme: store.preferences.appearance.colorScheme ?? colorScheme)
                    .accessibilityIdentifier("dashboard.title")
            }
        }
        .fleetUnadornedToolbarBackground()
        #endif
        brandToolbarItem
        #if os(iOS)
        if usesNumberFirstOverview && !store.isDemo {
            // Pull-to-search can replace the title without removing either action.
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 2) {
                    dashboardSettingsMenu
                    dashboardAddButton
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
            }
        } else {
            standardDashboardActions
        }
        #else
        standardDashboardActions
        #endif
    }

    @ToolbarContentBuilder
    private var standardDashboardActions: some ToolbarContent {
        if !showsSearch {
            ToolbarItem(placement: FleetToolbarLocation.trailing) {
                dashboardSettingsMenu
            }
            .fleetUnadornedToolbarBackground()
        }
        ToolbarItem(placement: FleetToolbarLocation.trailing) {
            dashboardAddButton
        }
        .fleetUnadornedToolbarBackground()
    }
    #endif

}

#if !HASHFLEET_DESKTOP_ADAPTER
extension DashboardView {
    var dashboardSettingsMenu: some View {
        Menu {
            Button {
                searchIsFocused = false
                routeToDashboardPage(.settings)
            } label: {
                Label("App settings", systemImage: "gearshape")
            }
            .keyboardShortcut(",", modifiers: .command)
            .accessibilityIdentifier("dashboard.openSettings")
            Button {
                Task { await refreshDashboard() }
            } label: {
                Label("Refresh fleet", systemImage: "arrow.clockwise")
            }
            .keyboardShortcut("r", modifiers: .command)
            Button {
                routeToDashboardPage(.about)
            } label: {
                Label("About", systemImage: "info.circle")
            }
            .accessibilityIdentifier("dashboard.openAbout")
            Button {
                routeToDashboardPage(.support)
            } label: {
                Label("Support Hash Fleet", systemImage: "heart")
            }
            .accessibilityIdentifier("dashboard.openSupport")
            if !store.isDemo, !store.devices.isEmpty {
                Divider()
                Button(role: .destructive) {
                    confirmingDeleteAll = true
                } label: {
                    Label("Delete all miners…", systemImage: "trash")
                }
                .accessibilityIdentifier("dashboard.deleteAllMiners")
            }
            Divider()
            dashboardViewModeMenu
            Menu {
                Button {
                    store.preferences.appearance = .system
                } label: {
                    Label("System (Auto)", systemImage: store.preferences.appearance == .system ? "checkmark" : "circle")
                }
                Button {
                    store.preferences.appearance = .light
                } label: {
                    Label("Light Mode", systemImage: store.preferences.appearance == .light ? "checkmark" : "sun.max")
                }
                Button {
                    store.preferences.appearance = .dark
                } label: {
                    Label("Dark Mode", systemImage: store.preferences.appearance == .dark ? "checkmark" : "moon")
                }
            } label: {
                Label(
                    "Appearance",
                    systemImage: store.preferences.appearance == .system ? "circle.righthalf.filled" : (colorScheme == .dark ? "moon" : "sun.max")
                )
            }
            .accessibilityValue(store.preferences.appearance.title)
        } label: {
            settingsToolbarIcon
                .foregroundStyle(FleetTheme.ink)
                #if !os(macOS)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                #endif
        }
        .fleetToolbarMenu()
        .accessibilityLabel("App settings and preferences")
        .accessibilityValue(
            store.preferences.appearance == .system
                ? "System · \(colorScheme == .dark ? "Dark" : "Light")"
                : store.preferences.appearance.title
        )
        .accessibilityIdentifier("dashboard.settingsMenu")
    }

    var dashboardAddButton: some View {
        Button {
            searchIsFocused = false
            showingAddMiner = true
        } label: {
            Image(systemName: "plus")
                .fleetFont(.body, weight: .semibold)
                #if !os(macOS)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                #endif
        }
        .fleetToolbarButton()
        .accessibilityLabel("Add a miner")
        .accessibilityIdentifier("dashboard.addMiner")
        .keyboardShortcut("n", modifiers: .command)
    }
}

extension DashboardView {
    @ViewBuilder
    private var settingsToolbarIcon: some View {
        #if os(macOS)
        // AppKit menu labels need an image, rather than the mobile vector-view label.
        Image(systemName: "gearshape")
            .font(.system(size: 14, weight: .medium))
        #else
        LucideIcon(FleetIcon.settings, size: FleetLayout.iconSize(22))
        #endif
    }

    /// Settings previews return to the underlying workspace before presenting the app-wide
    /// celebration. Real monitoring events do not need to dismiss the user's current sheet.
    private func flushPendingCelebrationPreview() {
        guard let kind = pendingCelebrationPreview else { return }
        pendingCelebrationPreview = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            FleetCelebrationPreview.request(kind: kind)
        }
    }

    private func refreshDashboard() async {
        insights.setDemo(store.isDemo)
        if store.preferences.externalDataEnabled {
            async let minerRefresh: Void = store.refresh()
            async let insightsRefresh: Void = insights.refresh(force: true)
            _ = await (minerRefresh, insightsRefresh)
        } else {
            insights.clearPublicData()
            await store.refresh()
        }
    }
}

#Preview("Fleet · demo") {
    let store = FleetStore(defaults: UserDefaults(suiteName: "app.hashfleet.preview")!)
    store.loadDemo()
    return NavigationStack { DashboardView(store: store) }
}
#endif
