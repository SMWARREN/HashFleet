#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

#if !HASHFLEET_DESKTOP_ADAPTER
#if os(macOS)
/// The workspace owns this route, not a Settings view also rendered in the tour sandbox.
struct FleetTourRoute: Hashable {}
#endif
#endif

struct MinerDetailDestinationView: View {
    let deviceID: UUID
    @Bindable var store: FleetStore
    let insights: MiningInsightsStore
    #if HASHFLEET_DESKTOP_ADAPTER
    let allowsSavedHistory: Bool
    let allowsExternalData: Bool
    let onOpenFirmwareTelemetry: @MainActor @Sendable () -> Void
    let onOpenDiagnostics: @MainActor @Sendable (MinerDevice, Bool, UUID) -> Void
    let onOpenCompatibility: @MainActor @Sendable (MinerDevice, UUID) -> Void
    let onOpenGeneralSettings: @MainActor @Sendable (MinerDevice, UUID) -> Void
    let onOpenMinerSettings: @MainActor @Sendable (MinerDevice, UUID) -> Void
    let onOpenEndpointExplorer: @MainActor @Sendable (MinerDevice, UUID) -> Void
    let onOpenLocalManagement: (@MainActor @Sendable (MinerLocalManagementAction, MinerDevice, UUID) -> Void)?
    let onReturnToFleet: @MainActor @Sendable () -> Void
    #else
    let onReturnToFleet: () -> Void
    #endif

    var body: some View {
        if let device = store.visibleDevices.first(where: { $0.id == deviceID }) {
            #if HASHFLEET_DESKTOP_ADAPTER
            // Recreate per-miner state on selection, including the history and address disclosure.
            ForEach([device], id: \.id) { item in
                MinerDetailView(
                    device: item, store: store, insights: insights,
                    liveConnectionError: store.liveConnectionErrors[item.id],
                    isLive: store.liveConnectedDeviceIDs.contains(item.id),
                    allowsSavedHistory: allowsSavedHistory,
                    allowsExternalData: allowsExternalData,
                    onOpenFirmwareTelemetry: onOpenFirmwareTelemetry,
                    onOpenDiagnostics: openDiagnostics(for: item, isDemo: store.isDemo),
                    onOpenCompatibility: compatibilityAction(for: item),
                    onOpenGeneralSettings: generalSettingsAction(for: item),
                    onOpenMinerSettings: minerSettingsAction(for: item),
                    onOpenEndpointExplorer: endpointExplorerAction(for: item),
                    onOpenLocalManagement: localManagementAction(for: item)
                )
            }
            #else
            MinerDetailView(
                device: device,
                store: store,
                insights: insights,
                liveConnectionError: store.liveConnectionErrors[device.id],
                isLive: store.liveConnectedDeviceIDs.contains(device.id)
            )
            #endif
        } else {
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopWorkspaceUnavailable(title: "Miner unavailable",
                explanation: "This miner was removed from your fleet or is unavailable in this version.",
                actionTitle: "Return to fleet", action: onReturnToFleet)
            #else
            FleetMissingMinerView(onReturnToFleet: onReturnToFleet)
            #endif
        }
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private func openDiagnostics(for device: MinerDevice, isDemo: Bool) -> @MainActor @Sendable () -> Void {
        let session = store.inventorySessionID
        return { onOpenDiagnostics(device, isDemo, session) }
    }

    private func compatibilityAction(for device: MinerDevice) -> @MainActor @Sendable () -> Void {
        let session = store.inventorySessionID
        return { onOpenCompatibility(device, session) }
    }

    private func generalSettingsAction(for device: MinerDevice) -> @MainActor @Sendable () -> Void {
        let session = store.inventorySessionID
        return { onOpenGeneralSettings(device, session) }
    }

    private func minerSettingsAction(for device: MinerDevice) -> @MainActor @Sendable () -> Void {
        let session = store.inventorySessionID
        return { onOpenMinerSettings(device, session) }
    }

    private func endpointExplorerAction(for device: MinerDevice) -> @MainActor @Sendable () -> Void {
        let session = store.inventorySessionID
        return { onOpenEndpointExplorer(device, session) }
    }

    private func localManagementAction(for device: MinerDevice) -> (@MainActor @Sendable (MinerLocalManagementAction) -> Void)? {
        guard let onOpenLocalManagement, !store.isDemo else { return nil }
        let session = store.inventorySessionID
        return { action in onOpenLocalManagement(action, device, session) }
    }
    #endif
}

#if !HASHFLEET_DESKTOP_ADAPTER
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
#endif

/// A desktop-first split navigation container for macOS and wide iPad displays.
struct FleetSplitView: View {
    #if HASHFLEET_DESKTOP_ADAPTER
    enum DesktopDetailRoute: Equatable {
        case sidebar(FleetSidebarDestination)
        case connectedPools
        case ckPoolLookup
        case firmwareTelemetry(UUID)
        case minerDiagnostics(MinerDevice, isDemo: Bool, session: UUID, presentation: UUID)
        case minerCompatibility(MinerDevice, session: UUID, presentation: UUID)
        case minerSettingsHub(MinerDevice, session: UUID, presentation: UUID)
        case minerGeneralSettings(MinerDevice, session: UUID, presentation: UUID)
        case minerPools(MinerDevice, session: UUID, presentation: UUID)
        case minerDisplaySettings(MinerDevice, session: UUID, presentation: UUID)
        case minerSettingsReading(DesktopMinerSettingsReading, MinerDevice, session: UUID, presentation: UUID)
        case minerEndpointCatalog(MinerDevice, session: UUID, presentation: UUID)
        case minerEndpointRead(MinerDevice, operation: DesktopMinerEndpointRead, session: UUID, presentation: UUID)
        case minerLocalManagement(MinerLocalManagementAction, MinerDevice, session: UUID, presentation: UUID)
        case framePacing
        case fleetActivity
        case alerts(DesktopAlertKind)
        case minerAlert(DesktopAlertKind, MinerDevice, isDemo: Bool, presentation: UUID)
    }

    enum DesktopAlertKind: Equatable {
        case temperature, power

        var title: String { self == .temperature ? "Temperature alerts" : "Power alerts" }
        var editorTitle: String { self == .temperature ? "Temperature alert" : "Power alert" }
    }

    struct DesktopBulkRemovalReview {
        let id = UUID()
        let session: UUID
        let revision: UUID
        let destination: DesktopDetailRoute
        let count: Int
    }

    enum DesktopModal {
        case addMiner(UUID)
        case dashboardWelcome(UUID)
        case minerActions(UUID, setExpanded: @MainActor @Sendable (Bool) -> Void)
        case deleteAll(DesktopBulkRemovalReview)

        var id: UUID {
            switch self {
            case .addMiner(let id), .dashboardWelcome(let id), .minerActions(let id, _): id
            case .deleteAll(let review): review.id
            }
        }
    }

    let store: FleetStore
    let insights: MiningInsightsStore
    let allowsDeviceConnections: Bool
    let allowsLocalChanges: Bool
    let allowsCompatibilityChecks: Bool
    let copyDiagnosticValue: DesktopSensitiveValueWriter?
    let addMinerFixture: DesktopAddMinerFixture?
    let fixtureReadClient: (@Sendable (MinerDevice) -> MinerAPIClient?)?
    let remainingScreenReadings: DesktopRemainingScreenReadings
    let labStatisticsRead: DesktopDashboardStatisticsRead?
    private let allowsLabRefresh: Bool
    let fileAcceptanceScope: DesktopFileAcceptanceScope?
    let performance: DesktopPerformanceSession
    #if os(Windows)
    @Environment(\.scenePhase) private var scenePhase
    #endif
    @State var focusState = DesktopSidebarFocus.StateValue()
    @State var searchRequest: UUID?
    @State var overviewSearch = ""
    @State var sidebarWidth = Double(FleetSidebarWidth.ideal)
    @State var desktopDetailPath: [DesktopDetailRoute] = []
    @State var desktopModal: DesktopModal?
    @State var desktopTour: FleetTourLessonSession?
    @State var endpointFilters = MinerEndpointCatalogFilters()
    @Binding var sidebarSelection: FleetSidebarDestination?
    #else
    @Environment(\.fleetPresentationResetID) private var externalPresentationResetID
    @Bindable var store: FleetStore
    var insights: MiningInsightsStore
    var coordinator: FleetGlanceCoordinator?
    var startupReady: Bool
    @Binding var fleetPath: NavigationPath
    @Binding var sidebarSelection: FleetSidebarDestination?
    var onPreviewCelebration: ((FleetCelebration.Kind) -> Void)?
    @SceneStorage("foldMenuVisible") private var foldMenuVisible = true
    @State private var detailPresentationResetID = UUID()
    @State var showingAddMiner = false
    #endif

    @State var columnVisibility: FleetWorkspaceVisibility = .all

    #if HASHFLEET_DESKTOP_ADAPTER
    init(store: FleetStore, insights: MiningInsightsStore, sidebarSelection: Binding<FleetSidebarDestination?>,
         allowsDeviceConnections: Bool = false, allowsLocalChanges: Bool? = nil,
         allowsCompatibilityChecks: Bool? = nil, performance: DesktopPerformanceSession,
         copyDiagnosticValue: DesktopSensitiveValueWriter? = nil, addMinerFixture: DesktopAddMinerFixture? = nil,
         fixtureReadClient: (@Sendable (MinerDevice) -> MinerAPIClient?)? = nil,
         remainingScreenReadings: DesktopRemainingScreenReadings = .init(),
         labStatisticsRead: DesktopDashboardStatisticsRead? = nil,
         allowsLabRefresh: Bool = false,
         fileAcceptanceScope: DesktopFileAcceptanceScope? = nil) {
        self.store = store
        self.insights = insights
        self.allowsDeviceConnections = allowsDeviceConnections
        // Test hosts may use isolated app-local persistence without enabling live data or files.
        self.allowsLocalChanges = allowsLocalChanges ?? allowsDeviceConnections
        // An injected read client overrides this setting without enabling monitoring or discovery.
        self.allowsCompatibilityChecks = allowsCompatibilityChecks ?? allowsDeviceConnections
        self.performance = performance
        self.copyDiagnosticValue = copyDiagnosticValue
        self.addMinerFixture = addMinerFixture
        self.fixtureReadClient = fixtureReadClient
        self.remainingScreenReadings = remainingScreenReadings
        self.labStatisticsRead = labStatisticsRead
        self.allowsLabRefresh = allowsLabRefresh
        self.fileAcceptanceScope = fileAcceptanceScope
        self._sidebarSelection = sidebarSelection
    }
    #endif

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Group {
            if let session = desktopTour {
                FleetTourView(session: session, dontShowAgain: tourSuppression(for: session),
                              onClose: { closeDesktopTour(session) })
            } else {
                desktopWorkspace
            }
        }
        .background(FleetTheme.canvas)
        .sheet(isPresented: desktopModalBinding) { desktopModalContent }
        .onChange(of: performanceScreenName, initial: true) { performance.show(performanceScreenName) }
        .onChange(of: sidebarSelection) {
            desktopModal = nil
            discardDesktopTour()
        }
        .onChange(of: canOfferDesktopDashboardChoice, initial: true) {
            guard canOfferDesktopDashboardChoice else {
                if case .dashboardWelcome = desktopModal { desktopModal = nil }
                return
            }
            // Do not open the native dialog synchronously while WinUI is mounting the workspace.
            Task { @MainActor in
                await Task.yield()
                guard canOfferDesktopDashboardChoice, desktopModal == nil else { return }
                desktopModal = .dashboardWelcome(UUID())
            }
        }
        #if os(Windows)
        .onChange(of: scenePhase, initial: true) { performance.monitor.setActive(scenePhase == .active) }
        #else
        .onAppear { performance.monitor.setActive(true) }
        #endif
        .onDisappear {
            desktopModal = nil
            discardDesktopTour()
            switch desktopDetailDestination {
            case .minerLocalManagement, .minerCompatibility, .minerGeneralSettings, .minerDisplaySettings,
                 .minerSettingsReading, .minerDiagnostics:
                popDesktopDetail()
            case .minerEndpointCatalog, .minerEndpointRead:
                desktopDetailPath.removeAll {
                    switch $0 {
                    case .minerEndpointCatalog, .minerEndpointRead: true
                    default: false
                    }
                }
            default: break
            }
            performance.stop()
        }
        #elseif os(iOS)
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
        #if HASHFLEET_DESKTOP_ADAPTER
        FleetSidebarView(selection: $sidebarSelection, store: store,
                         showingAddMiner: Binding(get: { showingAddMiner }, set: { showingAddMiner = $0 }),
                         onRefresh: { Task { await refreshFleet() } }, onSelect: activateSidebarDestination,
                         workspaceFocus: focusState.focus, searchRequest: searchRequest,
                         onReviewDeleteAll: allowsLocalChanges ? { @MainActor @Sendable in
                             if desktopModal == nil { presentBulkRemoval() }
                         } : nil)
        #else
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
        #endif
    }

    var standardSplitView: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        FleetWorkspaceSplit(columnVisibility: $columnVisibility, measuredWidth: $sidebarWidth) {
            sidebarColumn
        } detail: {
            detailContent
        }
        #else
        FleetWorkspaceSplit(columnVisibility: $columnVisibility) {
            sidebarColumn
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
        #endif
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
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
    #endif

    /// Selecting a destination also returns to its root, including reselecting
    /// Overview after opening a miner card in the detail NavigationStack.
    func activateSidebarDestination(_ destination: FleetSidebarDestination) {
        #if !HASHFLEET_DESKTOP_ADAPTER && os(macOS)
        FleetMacNavigationTrace.record("owner.sidebarActivation", "destination=\(destination)")
        #endif
        // Activation is an event, not a selection-value change. Binding propagation
        // may coalesce a repeated value before a custom setter observes it.
        #if !HASHFLEET_DESKTOP_ADAPTER
        detailPresentationResetID = UUID()
        #endif
        #if HASHFLEET_DESKTOP_ADAPTER
        desktopModal = nil
        desktopDetailPath.removeAll()
        #else
        showingAddMiner = false
        fleetPath = NavigationPath()
        #endif
        sidebarSelection = destination
    }

    /// The existing workspace owns all three bindings. Do not also dismiss from the
    /// child or broadcast an external Open Fleet intent, which reopens this window.
    func completeBulkAdd() {
        showingAddMiner = false
        #if HASHFLEET_DESKTOP_ADAPTER
        desktopDetailPath.removeAll()
        #else
        if !fleetPath.isEmpty { fleetPath = NavigationPath() }
        #endif
        if sidebarSelection != .overview { sidebarSelection = .overview }
    }

    private func refreshFleet() async {
        insights.setDemo(store.isDemo)
        #if HASHFLEET_DESKTOP_ADAPTER
        if !allowsDeviceConnections {
            if allowsLabRefresh && !store.isDemo {
                await store.refresh()
            } else if store.isDemo && !allowsLabRefresh {
                await insights.refresh(force: true)
            }
            return
        }
        #endif
        if store.preferences.externalDataEnabled {
            async let minerRefresh: Void = store.refresh()
            async let insightsRefresh: Void = insights.refresh(force: true)
            _ = await (minerRefresh, insightsRefresh)
        } else {
            await store.refresh()
        }
    }
}
