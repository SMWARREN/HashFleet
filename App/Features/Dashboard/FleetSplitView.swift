import SwiftUI
import HashFleetCore

#if os(macOS)
/// The workspace owns this route, not a Settings view also rendered in the tour sandbox.
struct FleetTourRoute: Hashable {}
#endif

struct MinerDetailDestinationView: View {
    let deviceID: UUID
    @Bindable var store: FleetStore
    let insights: MiningInsightsStore
    let onReturnToFleet: () -> Void

    var body: some View {
        if let device = store.visibleDevices.first(where: { $0.id == deviceID }) {
            MinerDetailView(
                device: device,
                store: store,
                insights: insights,
                liveConnectionError: store.liveConnectionErrors[device.id],
                isLive: store.liveConnectedDeviceIDs.contains(device.id)
            )
        } else {
            FleetMissingMinerView(onReturnToFleet: onReturnToFleet)
        }
    }
}

private struct FleetMissingMinerView: View {
    let onReturnToFleet: () -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            panel.fixedSize(horizontal: false, vertical: true)
            ScrollView { panel }
                .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FleetTheme.canvas.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
    }

    private var panel: some View {
        let shape = RoundedRectangle(cornerRadius: 24)
        return VStack(spacing: 20) {
            Image(systemName: "cpu")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 72, height: 72)
                .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 20))
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("Miner unavailable")
                    .fleetFont(.largeTitle, weight: .bold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("unavailableMiner.title")
                Text("This miner was removed from your fleet or is unavailable in this version.")
                    .fleetFont(.body)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("unavailableMiner.message")
            }
            .fixedSize(horizontal: false, vertical: true)

            Button(action: onReturnToFleet) {
                Label("Return to fleet", systemImage: "square.grid.2x2")
            }
            .buttonStyle(FleetPrimaryButtonStyle())
            .accessibilityIdentifier("unavailableMiner.return")
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: 460)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetTheme.accent.opacity(0.28)).allowsHitTesting(false) }
        .padding(20)
        .frame(maxWidth: .infinity)
    }
}

/// A desktop-first split navigation container for macOS and wide iPad displays.
struct FleetSplitView: View {
    @Environment(\.fleetPresentationResetID) private var externalPresentationResetID
    @Bindable var store: FleetStore
    var insights: MiningInsightsStore
    var coordinator: FleetGlanceCoordinator?
    var startupReady: Bool
    @Binding var fleetPath: NavigationPath
    @Binding var sidebarSelection: FleetSidebarDestination?
    var onPreviewCelebration: ((FleetCelebration.Kind) -> Void)?

    @State private var showingAddMiner = false
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @SceneStorage("foldMenuVisible") private var foldMenuVisible = true
    @State private var detailPresentationResetID = UUID()

    var body: some View {
        #if os(iOS)
        GeometryReader { proxy in
            if let foldWidth = FleetLayout.foldSidebarWidth(forWindowWidth: proxy.size.width) {
                foldedOpenLayout(sidebarWidth: foldWidth)
            } else {
                standardSplitView
            }
        }
        #else
        standardSplitView
        #endif
    }

    #if os(iOS)
    /// Unfolded iPhone Duo: UIKit's split controller would overlay and dim the page at this
    /// width, so an open menu is docked on the whole left panel and the page fills the right,
    /// meeting at the fold. Closing the menu gives the page the full screen.
    private func foldedOpenLayout(sidebarWidth: CGFloat) -> some View {
        HStack(spacing: 0) {
            if foldMenuVisible {
                NavigationStack {
                    sidebarColumn
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                foldMenuToggle
                            }
                        }
                }
                .frame(width: sidebarWidth)
                .transition(.move(edge: .leading))
                Divider()
            }
            detailColumn
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topLeading) {
                    if !foldMenuVisible {
                        foldMenuToggle
                            .padding(.leading, 12)
                            .padding(.top, 6)
                    }
                }
        }
        .animation(.snappy, value: foldMenuVisible)
        .id(detailPresentationResetID)
        .fleetDismissPresentationsOnNavigation { showingAddMiner = false }
        .onChange(of: externalPresentationResetID) { _, requestID in
            detailPresentationResetID = requestID
        }
    }

    private var foldMenuToggle: some View {
        Button {
            foldMenuVisible.toggle()
        } label: {
            Image(systemName: "sidebar.left")
                .font(.title3)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(FleetTheme.accent)
        .accessibilityLabel(foldMenuVisible ? "Hide menu" : "Show menu")
        .accessibilityIdentifier("fold.menuToggle")
    }
    #endif

    private var sidebarColumn: some View {
        FleetSidebarView(
            selection: $sidebarSelection,
            store: store,
            insights: insights,
            showingAddMiner: $showingAddMiner,
            onRefresh: { Task { await refreshFleet() } },
            onSelect: activateSidebarDestination
        )
        .navigationTitle("Hash Fleet")
        .fleetWindowToolbarChrome()
    }

    private var standardSplitView: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            sidebarColumn
            // Both platforms: without a width the Mac restores a collapsed column that truncates
            // every sidebar label ("Mine…", "Network in…").
            .navigationSplitViewColumnWidth(
                min: FleetLayout.sidebarMinimumWidth,
                ideal: FleetLayout.sidebarIdealWidth,
                max: FleetLayout.sidebarMaximumWidth
            )
        } detail: {
            detailColumn
        }
        // The split container owns navigation state beyond fleetPath, including
        // direct destination links. Reset that owner on activation, not merely its
        // detail stack, which can retain the previous screen on same-root clicks.
        .id(detailPresentationResetID)
        .navigationSplitViewStyle(.balanced)
        #if os(macOS)
        .toolbar {
            if #available(macOS 26.0, *) {
                // Restyle the system-owned item rather than adding a second toggle.
                DefaultToolbarItem(kind: .sidebarToggle)
                    .sharedBackgroundVisibility(.hidden)
            }
        }
        #endif
        .fleetWindowToolbarChrome()
        .fleetMacScreenSizing()
        .fleetDismissPresentationsOnNavigation { showingAddMiner = false }
        .onChange(of: externalPresentationResetID) { _, requestID in
            #if os(macOS)
            FleetMacNavigationTrace.record("owner.externalReset")
            #endif
            detailPresentationResetID = requestID
        }
    }

    private var detailColumn: some View {
            NavigationStack(path: $fleetPath) {
                detailContent
                    .navigationDestination(for: FleetMinerRoute.self) { route in
                        minerDestination(route.deviceID)
                    }
                    .navigationDestination(for: FleetSupportRoute.self) { _ in
                        DeveloperSupportView()
                            .environment(\.fleetStandalonePage, FleetLayout.isMac)
                            .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
                    }
                    #if os(macOS)
                    .navigationDestination(for: FleetTourRoute.self) { _ in
                        FleetTourView(dontShowAgain: Binding(
                            get: { store.preferences.suppressFeatureTour },
                            set: { store.preferences.suppressFeatureTour = $0 }
                        ), onPreviewCelebration: onPreviewCelebration)
                        .environment(\.fleetFullWindowPresentation, true)
                        .environment(\.fleetStandalonePage, false)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .onDisappear { store.preferences.hasSeenFeatureTour = true }
                    }
                    .navigationDestination(for: FleetMinerSettingsRoute.self) { route in
                        if let device = store.visibleDevices.first(where: { $0.id == route.deviceID }) {
                            Group {
                                if route.category == .tuning {
                                    MinerTuningPreviewRoute(device: device, store: store, insights: insights)
                                } else {
                                    MinerSettingsView(device: device, store: store, insights: insights,
                                                      initialCategory: route.category)
                                }
                            }
                            .fleetDesktopBranding(
                                sidebarVisible: columnVisibility != .detailOnly,
                                includesPrincipalBrand: route.category != .tuning
                            )
                        }
                    }
                    #endif
                    .fleetPagePresentation(isPresented: $showingAddMiner) {
                        AddMinerView(store: store, onBulkAddSuccess: completeBulkAdd)
                            .fleetPageSheet()
                    }
            }
            .id(sidebarSelection)
            .environment(\.fleetPresentationResetID, detailPresentationResetID)
            .onChange(of: sidebarSelection) { _, _ in
                #if os(macOS)
                FleetMacNavigationTrace.record("owner.selectionChanged", "pathCount=\(fleetPath.count)")
                #endif
                fleetPath = NavigationPath()
            }
    }

    /// Selecting a destination also returns to its root, including reselecting
    /// Overview after opening a miner card in the detail NavigationStack.
    private func activateSidebarDestination(_ destination: FleetSidebarDestination) {
        #if os(macOS)
        FleetMacNavigationTrace.record("owner.sidebarActivation", "destination=\(destination)")
        #endif
        // Activation is an event, not a selection-value change. Binding propagation
        // may coalesce a repeated value before a custom setter observes it.
        detailPresentationResetID = UUID()
        showingAddMiner = false
        fleetPath = NavigationPath()
        sidebarSelection = destination
    }

    /// The existing workspace owns all three bindings. Do not also dismiss from the
    /// child or broadcast an external Open Fleet intent, which reopens this window.
    private func completeBulkAdd() {
        showingAddMiner = false
        if !fleetPath.isEmpty { fleetPath = NavigationPath() }
        if sidebarSelection != .overview { sidebarSelection = .overview }
    }

    private func refreshFleet() async {
        insights.setDemo(store.isDemo)
        if store.preferences.externalDataEnabled {
            async let minerRefresh: Void = store.refresh()
            async let insightsRefresh: Void = insights.refresh(force: true)
            _ = await (minerRefresh, insightsRefresh)
        } else {
            await store.refresh()
        }
    }

    private func minerDestination(_ deviceID: UUID) -> some View {
        MinerDetailDestinationView(deviceID: deviceID, store: store, insights: insights) {
            activateSidebarDestination(.overview)
        }
        .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
    }

    @ViewBuilder
    private var detailContent: some View {
        switch sidebarSelection ?? .overview {
        case .overview:
            DashboardView(
                store: store,
                insights: insights,
                coordinator: coordinator,
                startupReady: startupReady,
                onToggleSidebar: {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        columnVisibility = columnVisibility == .all ? .detailOnly : .all
                    }
                },
                onSelectSidebarDestination: activateSidebarDestination
            )
            .fleetDesktopBranding(
                sidebarVisible: columnVisibility != .detailOnly,
                includesPrincipalBrand: false
            )
        case .miner(let deviceID):
            minerDestination(deviceID)
        case .network:
            NetworkInsightsView(fleet: store, insights: insights)
                .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
        case .energy:
            FleetEnergyView(store: store)
                .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
        case .achievements:
            MiningAchievementsView(devices: FleetReleaseFeatures.visibleDevices(store.isDemo ? store.savedDevices : store.devices))
                .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
        case .reports:
            FleetReportView(store: store)
                .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
        case .backup:
            FleetBackupView(store: store)
                .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
        case .monitoring:
            if let coordinator {
                MonitoringSettingsView(
                    store: store,
                    coordinator: coordinator,
                    usesWorkspacePath: true,
                    onPreviewCelebration: onPreviewCelebration,
                    showPoolIconDemo: { activateSidebarDestination(.overview) }
                )
                .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
            } else {
                ContentUnavailableView(
                    "Monitoring Unavailable",
                    systemImage: "bell.slash",
                    description: Text("Glance coordinator is not configured.")
                )
            }
        case .preferences:
            FleetPreferencesView(
                preferences: store.preferences,
                store: store,
                onPreviewCelebration: onPreviewCelebration
            )
            .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
        case .about:
            AboutView(store: store)
                .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
        case .support:
            DeveloperSupportView()
                .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
        }
    }
}
