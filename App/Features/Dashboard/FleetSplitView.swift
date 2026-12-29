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
    private enum DesktopDetailRoute: Equatable {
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

    private enum DesktopAlertKind: Equatable {
        case temperature, power

        var title: String { self == .temperature ? "Temperature alerts" : "Power alerts" }
        var editorTitle: String { self == .temperature ? "Temperature alert" : "Power alert" }
    }

    private struct DesktopBulkRemovalReview {
        let id = UUID()
        let session: UUID
        let revision: UUID
        let destination: DesktopDetailRoute
        let count: Int
    }

    private enum DesktopModal {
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
    private let allowsLocalChanges: Bool
    private let allowsCompatibilityChecks: Bool
    private let copyDiagnosticValue: DesktopSensitiveValueWriter?
    private let addMinerFixture: DesktopAddMinerFixture?
    private let fixtureReadClient: (@Sendable (MinerDevice) -> MinerAPIClient?)?
    private let remainingScreenReadings: DesktopRemainingScreenReadings
    private let labStatisticsRead: DesktopDashboardStatisticsRead?
    private let allowsLabRefresh: Bool
    private let fileAcceptanceScope: DesktopFileAcceptanceScope?
    let performance: DesktopPerformanceSession
    #if os(Windows)
    @Environment(\.scenePhase) private var scenePhase
    #endif
    @State private var focusState = DesktopSidebarFocus.StateValue()
    @State private var searchRequest: UUID? = nil
    @State private var overviewSearch = ""
    @State private var sidebarWidth = Double(FleetSidebarWidth.ideal)
    @State private var desktopDetailPath: [DesktopDetailRoute] = []
    @State private var desktopModal: DesktopModal?
    @State private var desktopTour: FleetTourLessonSession?
    @State private var endpointFilters = MinerEndpointCatalogFilters()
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
    @State private var showingAddMiner = false
    #endif

    @State private var columnVisibility: FleetWorkspaceVisibility = .all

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

    #if HASHFLEET_DESKTOP_ADAPTER
    private var desktopWorkspace: some View {
        VStack(spacing: 0) {
            DesktopWorkspaceChrome(
                pageTitle: workspacePageTitle, isSidebarVisible: columnVisibility == .all,
                sidebarWidth: sidebarWidth, focus: focusState.focus,
                onToggle: toggleDesktopSidebar, onFind: requestDesktopSearch,
                onSettings: { activateSidebarDestination(.monitoring) },
                onAdd: { showingAddMiner = true },
                onBack: desktopDetailPath.isEmpty ? nil : popDesktopDetail
            )
            standardSplitView
            // Use a footer so diagnostics never cover a fleet control or steal its hit test.
            FleetPerformanceOverlay(monitor: performance.monitor)
        }
    }

    private func openDesktopTour(_ essentials: Bool) {
        guard desktopTour == nil, desktopModal == nil, desktopDetailDestination == .sidebar(.monitoring),
              !store.isGuidedDemo else { return }
        desktopTour = FleetTourLessonSession(showsEssentialsWalkthrough: essentials)
    }

    private func closeDesktopTour(_ session: FleetTourLessonSession) {
        guard desktopTour?.id == session.id else { return }
        discardDesktopTour()
        if allowsLocalChanges, !store.isDemo { store.preferences.hasSeenFeatureTour = true }
    }

    private func discardDesktopTour() {
        desktopTour?.close()
        desktopTour = nil
    }

    private func tourSuppression(for session: FleetTourLessonSession) -> Binding<Bool>? {
        guard allowsLocalChanges, !store.isDemo else { return nil }
        return Binding(get: { store.preferences.suppressFeatureTour }, set: { suppressed in
            guard desktopTour?.id == session.id, !session.isClosed, !store.isDemo else { return }
            store.preferences.suppressFeatureTour = suppressed
        })
    }

    private var desktopDetailDestination: DesktopDetailRoute {
        desktopDetailPath.last ?? .sidebar(sidebarSelection ?? .overview)
    }

    private var showingAddMiner: Bool {
        get {
            if case .addMiner = desktopModal { return true }
            return false
        }
        nonmutating set {
            if newValue, desktopModal == nil, desktopTour == nil { desktopModal = .addMiner(UUID()) }
            if !newValue, showingAddMiner { desktopModal = nil }
        }
    }

    private var desktopModalBinding: Binding<Bool> {
        let presentation = desktopModal?.id
        return Binding(get: { desktopModal != nil }, set: { presented in
            guard !presented, desktopModal?.id == presentation else { return }
            if case .dashboardWelcome(let id) = desktopModal { finishDesktopDashboardChoice(nil, presentation: id) }
            desktopModal = nil
        })
    }

    private var canOfferDesktopDashboardChoice: Bool {
        allowsLocalChanges && !store.isDemo && store.devices.isEmpty && store.persistenceError == nil
            && store.preferences.shouldOfferDashboardChoice && desktopDetailDestination == .sidebar(.overview)
            && desktopTour == nil
    }

    private func finishDesktopDashboardChoice(_ mode: FleetPreferences.DashboardMode?, presentation: UUID) {
        guard case .dashboardWelcome(let current) = desktopModal, current == presentation,
              canOfferDesktopDashboardChoice else { return }
        desktopModal = nil
        if let mode {
            store.preferences.dashboardMode = mode
        } else {
            store.preferences.continueWithCurrentDashboard()
        }
    }

    @ViewBuilder private var desktopModalContent: some View {
        // WinUI only allows one ContentDialog in this window. Change the content in place
        // when Miner actions advances to review rather than wait for a programmatic dismissal.
        switch desktopModal {
        case .dashboardWelcome(let presentation):
            DesktopDashboardWelcomeSheet(choose: { finishDesktopDashboardChoice($0, presentation: presentation) },
                                         continueWithCurrent: { finishDesktopDashboardChoice(nil, presentation: presentation) })
        case .addMiner(let presentation):
            AddMinerView(store: store, onBulkAddSuccess: {
                if desktopModal?.id == presentation { completeBulkAdd() }
            }, allowsDeviceConnections: allowsDeviceConnections, isCurrentPresentation: {
                desktopModal?.id == presentation
            }, fixture: addMinerFixture)
        case .minerActions(let presentation, let setExpanded):
            DashboardMinerActionsSheet(store: store, onSetExpanded: { expanded in
                if desktopModal?.id == presentation { setExpanded(expanded) }
            }, onReviewDeleteAll: allowsLocalChanges ? { @MainActor @Sendable in
                if desktopModal?.id == presentation { presentBulkRemoval() }
            } : nil)
        case .deleteAll(let review):
            FleetDeleteAllConfirmation(reviewedCount: review.count, canDelete: canDeleteReviewedFleet(review),
                                       onDelete: { deleteReviewedFleet(review) })
        case nil:
            EmptyView()
        }
    }

    private func openDesktopMinerActions(setExpanded: @escaping @MainActor @Sendable (Bool) -> Void) {
        guard desktopModal == nil, desktopTour == nil, desktopDetailDestination == .sidebar(.overview) else { return }
        desktopModal = .minerActions(UUID(), setExpanded: setExpanded)
    }

    private func presentBulkRemoval() {
        guard allowsLocalChanges, !store.isDemo, !store.devices.isEmpty else { return }
        desktopModal = .deleteAll(.init(session: store.inventorySessionID, revision: store.inventoryRevision,
                                       destination: desktopDetailDestination, count: store.devices.count))
    }

    private func canDeleteReviewedFleet(_ review: DesktopBulkRemovalReview) -> Bool {
        allowsLocalChanges && !store.isDemo && desktopModal?.id == review.id
            && desktopDetailDestination == review.destination && store.inventorySessionID == review.session
            && store.inventoryRevision == review.revision && review.count > 0
    }

    private func deleteReviewedFleet(_ review: DesktopBulkRemovalReview) -> String? {
        guard canDeleteReviewedFleet(review) else { return "The saved fleet changed. Close and reopen this review to continue." }
        guard store.devices.allSatisfy({ !store.achievementMergeProtectedIDs.contains($0.id) }) else {
            return "An achievement-history merge is finishing. Try again when the refresh finishes. Nothing was removed."
        }
        desktopModal = nil
        store.removeAllMiners()
        activateSidebarDestination(.overview)
        return nil
    }

    private var workspacePageTitle: String {
        switch desktopDetailDestination {
        case .sidebar(.miner(let id)): store.visibleDevices.first { $0.id == id }?.name ?? "Miner"
        case .sidebar(.preferences): "Fleet preferences"
        case .sidebar(let destination): destination.fixedTitle ?? "Overview"
        case .connectedPools: "Connected pool stats"
        case .ckPoolLookup: "CKPool lookup"
        case .firmwareTelemetry: "Firmware telemetry"
        case .minerDiagnostics: "Diagnostics"
        case .minerCompatibility: "Check compatibility"
        case .minerSettingsHub: "Miner settings"
        case .minerGeneralSettings: "General"
        case .minerPools: "Pools"
        case .minerDisplaySettings: "Display"
        case .minerSettingsReading(let reading, _, _, _): reading.title
        case .minerEndpointCatalog: "Endpoint explorer"
        case .minerEndpointRead(_, let operation, _, _): operation.endpoint.title
        case .minerLocalManagement(let action, _, _, _): action.title
        case .framePacing: "Frame Pacing"
        case .fleetActivity: "Fleet activity"
        case .alerts(let kind): kind.title
        case .minerAlert(let kind, _, _, _): kind.editorTitle
        }
    }

    private var performanceScreenName: String {
        if let desktopTour { return desktopTour.title }
        if showingAddMiner { return "Add Miner" }
        switch desktopDetailDestination {
        case .sidebar(.overview): return "Fleet"
        case .sidebar(.miner): return "Miner"
        case .sidebar(.reports): return "Fleet Reports"
        case .sidebar(.energy): return "Electricity estimates"
        case .sidebar(.backup): return "Backup & restore"
        default: return workspacePageTitle
        }
    }

    private func pushDesktopDetail(_ destination: FleetSidebarDestination) {
        pushDesktopPage(.sidebar(destination))
    }

    private func pushDesktopPage(_ route: DesktopDetailRoute) {
        guard desktopTour == nil, route != desktopDetailDestination else { return }
        desktopModal = nil
        desktopDetailPath.append(route)
    }

    private func openDesktopDiagnostics(_ device: MinerDevice, isDemo: Bool, session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              matchesDiagnosticsDevice(device, isDemo: isDemo, session: session),
              store.snapshot(for: device.id)?.info != nil else { return }
        pushDesktopPage(.minerDiagnostics(device, isDemo: isDemo, session: session, presentation: UUID()))
    }

    private func matchesDiagnosticsDevice(_ device: MinerDevice, isDemo: Bool, session: UUID) -> Bool {
        guard store.inventorySessionID == session, isDemo == store.isDemo, device.kind != .xmrig else { return false }
        let matches = store.visibleDevices.filter { $0.id == device.id }
        return matches.count == 1 && matches.first == device
    }

    private func matchedDesktopESPMiner(_ device: MinerDevice, session: UUID) -> MinerDevice? {
        guard store.inventorySessionID == session, device.kind == .espMiner else { return nil }
        let matches = store.visibleDevices.filter { $0.id == device.id }
        guard matches.count == 1, let current = matches.first,
              current.kind == device.kind, current.address == device.address else { return nil }
        return current
    }

    private func openDesktopCompatibility(_ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              let current = matchedDesktopESPMiner(device, session: session) else { return }
        pushDesktopPage(.minerCompatibility(current, session: session, presentation: UUID()))
    }

    private func openDesktopGeneralSettings(_ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              let current = matchedDesktopESPMiner(device, session: session),
              MinerGeneralSettingsReadingsPage.isAvailable(for: current) else { return }
        pushDesktopPage(.minerGeneralSettings(current, session: session, presentation: UUID()))
    }

    private func openOverviewMinerSettings(_ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.overview),
              let current = matchedDesktopESPMiner(device, session: session) else { return }
        pushDesktopPage(.minerSettingsHub(current, session: session, presentation: UUID()))
    }

    private func openDesktopMinerSettings(_ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              let current = matchedDesktopESPMiner(device, session: session) else { return }
        pushDesktopPage(.minerSettingsHub(current, session: session, presentation: UUID()))
    }

    private func openDesktopEndpointExplorer(_ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              matchedDesktopESPMiner(device, session: session) == device else { return }
        endpointFilters = .init()
        pushDesktopPage(.minerEndpointCatalog(device, session: session, presentation: UUID()))
    }

    private func canManage(_ device: MinerDevice, session: UUID) -> Bool {
        allowsLocalChanges && !store.isDemo && store.inventorySessionID == session
            && store.visibleDevices.contains(device) && store.devices.filter { $0.id == device.id }.count == 1
    }

    private func openDesktopMinerManagement(_ action: MinerLocalManagementAction, _ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              canManage(device, session: session) else { return }
        pushDesktopPage(.minerLocalManagement(action, device, session: session, presentation: UUID()))
    }

    private func popDesktopDetail() {
        desktopModal = nil
        _ = desktopDetailPath.popLast()
    }

    private func requestDesktopSearch() {
        columnVisibility = .all
        searchRequest = UUID()
    }

    private func toggleDesktopSidebar() {
        if columnVisibility == .all {
            searchRequest = nil
            columnVisibility = .detailOnly
        } else {
            columnVisibility = .all
        }
    }
    #endif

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

    private var standardSplitView: some View {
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
    private func activateSidebarDestination(_ destination: FleetSidebarDestination) {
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
    private func completeBulkAdd() {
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
            if allowsLabRefresh && !store.isDemo { await store.refresh() }
            else if store.isDemo && !allowsLabRefresh { await insights.refresh(force: true) }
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

    #if HASHFLEET_DESKTOP_ADAPTER
    private var desktopReports: some View {
        if let scope = fileAcceptanceScope {
            return FleetReportView(store: store, allowsFileAccess: true, chooseExportDestination: { name, format in
                try scope.save(name: name, fileExtension: format.rawValue, typeName: format.rawValue.uppercased())
            })
        }
        let addMiner: (@MainActor @Sendable () -> Void)?
        if allowsDeviceConnections {
            addMiner = { showingAddMiner = true }
        } else {
            addMiner = nil
        }
        return FleetReportView(store: store, allowsFileAccess: allowsDeviceConnections, onAddMiner: addMiner)
    }

    private var desktopBackup: FleetBackupView {
        guard let scope = fileAcceptanceScope else {
            return FleetBackupView(store: store, allowsFileAccess: allowsDeviceConnections)
        }
        return FleetBackupView(store: store, allowsFileAccess: true, pickBackup: { try scope.openBackup() },
                               pickBackupDestination: {
            try scope.save(name: "hash-fleet-backup.json", fileExtension: "json", typeName: "Hash Fleet backup")
        })
    }

    private var desktopAlertDevices: [MinerDevice] {
        // Unlike the Apple live app, the Windows demo never reads or presents saved real miners.
        store.visibleDevices
    }

    @ViewBuilder private func alertRoster(_ kind: DesktopAlertKind) -> some View {
        let isDemo = store.isDemo
        let open: (MinerDevice) -> Void = { device in
            guard desktopDetailDestination == .alerts(kind), store.isDemo == isDemo,
                  desktopAlertDevices.contains(device) else { return }
            pushDesktopPage(.minerAlert(kind, device, isDemo: isDemo, presentation: UUID()))
        }
        switch kind {
        case .temperature:
            FleetTemperatureAlertsView(devices: desktopAlertDevices, preferences: store.temperatureAlerts,
                                       isDemo: store.isDemo, onOpenMiner: open)
        case .power:
            FleetPowerAlertsView(devices: desktopAlertDevices, preferences: store.powerAlerts,
                                 isDemo: store.isDemo, onOpenMiner: open)
        }
    }

    @ViewBuilder private func alertEditor(_ kind: DesktopAlertKind, device: MinerDevice, isDemo: Bool,
                                         presentation: UUID) -> some View {
        let route = DesktopDetailRoute.minerAlert(kind, device, isDemo: isDemo, presentation: presentation)
        if isDemo == store.isDemo, desktopAlertDevices.contains(device) {
            ForEach([presentation], id: \.self) { _ in
                let close: @MainActor @Sendable () -> Void = {
                    guard desktopDetailDestination == route else { return }
                    popDesktopDetail()
                }
                let canSave: @MainActor @Sendable () -> Bool = {
                    allowsLocalChanges && !isDemo && !store.isDemo
                        && desktopDetailDestination == route && desktopAlertDevices.contains(device)
                }
                switch kind {
                case .temperature:
                    MinerTemperatureAlertSettingsView(device: device, preferences: store.temperatureAlerts,
                        isDemo: isDemo, allowsPreferenceChanges: allowsLocalChanges, canSave: canSave, onCancel: close)
                case .power:
                    MinerPowerAlertSettingsView(device: device, preferences: store.powerAlerts,
                        isDemo: isDemo, allowsPreferenceChanges: allowsLocalChanges, canSave: canSave, onCancel: close)
                }
            }
        } else {
            DesktopWorkspaceUnavailable(title: "Miner unavailable",
                explanation: "The selected miner is no longer visible in this workspace.",
                actionTitle: "Back to alerts", action: popDesktopDetail)
        }
    }

    @ViewBuilder private func minerManagementPage(_ action: MinerLocalManagementAction, device: MinerDevice,
                                                 session: UUID, presentation: UUID) -> some View {
        let route = DesktopDetailRoute.minerLocalManagement(action, device, session: session, presentation: presentation)
        let close: @MainActor @Sendable () -> Void = {
            guard desktopDetailDestination == route else { return }
            popDesktopDetail()
        }
        if canManage(device, session: session) {
            ForEach([presentation], id: \.self) { _ in
                let canCommit: @MainActor @Sendable () -> Bool = {
                    desktopModal == nil && desktopDetailDestination == route && canManage(device, session: session)
                }
                switch action {
                case .rename:
                    MinerRenameSheet(store: store, device: device, canCommit: canCommit, onClose: close)
                case .remove:
                    MinerRemoveConfirmation(store: store, device: device, canCommit: canCommit, onClose: close) {
                        guard desktopDetailDestination == route else { return }
                        activateSidebarDestination(.overview)
                    }
                }
            }
        } else {
            DesktopWorkspaceUnavailable(title: "Miner unavailable",
                explanation: "The saved entry or workspace changed. Go back and reopen this action to continue.",
                actionTitle: "Back to miner", action: close)
        }
    }

    @ViewBuilder private func minerDiagnosticsPage(device: MinerDevice, isDemo: Bool,
                                                   session: UUID, presentation: UUID) -> some View {
        let route = DesktopDetailRoute.minerDiagnostics(device, isDemo: isDemo, session: session, presentation: presentation)
        if matchesDiagnosticsDevice(device, isDemo: isDemo, session: session),
           let snapshot = store.snapshot(for: device.id), let info = snapshot.info {
            ForEach([presentation], id: \.self) { _ in
                let copySSID: DesktopSensitiveCopyAction = { value in
                    guard !isDemo, !store.isGuidedDemo, desktopTour == nil, desktopModal == nil,
                          desktopDetailDestination == route, let copyDiagnosticValue,
                          matchesDiagnosticsDevice(device, isDemo: false, session: session),
                          let current = store.snapshots[device.id]?.info,
                          let ssid = MinerDiagnosticsModel.parseNonEmptyString(current.raw, keys: "ssid"),
                          ssid.utf16.elementsEqual(value.utf16) else { return .denied }
                    return copyDiagnosticValue(value) ? .copied : .unavailable
                }
                MinerDiagnosticsView(model: .init(info: info), page: .init(
                    minerName: device.name, readingSource: MinerDiagnosticsView.readingSource(for: snapshot, isDemo: isDemo),
                    copySSID: isDemo || store.isGuidedDemo || copyDiagnosticValue == nil ? nil : copySSID))
            }
        } else {
            DesktopWorkspaceUnavailable(title: "Readings unavailable",
                explanation: "No snapshot is available for this miner in the current workspace.",
                actionTitle: "Back to miner", action: {
                    if desktopDetailDestination == route { popDesktopDetail() }
                })
        }
    }

    private func readClient(for device: MinerDevice) -> MinerAPIClient? {
        if let fixtureReadClient { return fixtureReadClient(device) }
        guard allowsCompatibilityChecks else { return nil }
        return MinerAPIClient(device: device, session: store.session)
    }

    @ViewBuilder private func minerCompatibilityPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
        let route = DesktopDetailRoute.minerCompatibility(device, session: session, presentation: presentation)
        if let current = matchedDesktopESPMiner(device, session: session) {
            ForEach([presentation], id: \.self) { _ in
                let client = readClient(for: current)
                let canCheck: @MainActor @Sendable () -> Bool = {
                    !store.isDemo && desktopModal == nil && desktopDetailDestination == route
                        && matchedDesktopESPMiner(device, session: session) == current
                }
                MinerCompatibilityView(device: current, store: store,
                    canRunCheck: client == nil ? nil : canCheck, readClient: client)
            }
        } else {
            DesktopWorkspaceUnavailable(title: "Miner unavailable",
                explanation: "The saved endpoint or workspace changed. Go back and reopen this check to continue.",
                actionTitle: "Back to miner", action: {
                    if desktopDetailDestination == route { popDesktopDetail() }
                })
        }
    }

    @ViewBuilder private func minerSettingsHubPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
        let route = DesktopDetailRoute.minerSettingsHub(device, session: session, presentation: presentation)
        if let current = matchedDesktopESPMiner(device, session: session) {
            ForEach([presentation], id: \.self) { _ in
                let openGeneral: @MainActor @Sendable () -> Void = {
                    guard desktopModal == nil, desktopDetailDestination == route,
                          let selected = matchedDesktopESPMiner(device, session: session),
                          MinerGeneralSettingsReadingsPage.isAvailable(for: selected) else { return }
                    pushDesktopPage(.minerGeneralSettings(selected, session: session, presentation: UUID()))
                }
                let openDisplay: @MainActor @Sendable () -> Void = {
                    guard desktopModal == nil, desktopDetailDestination == route,
                          let selected = matchedDesktopESPMiner(device, session: session),
                          MinerDisplaySettingsReadingsPage.isAvailable(for: selected) else { return }
                    pushDesktopPage(.minerDisplaySettings(selected, session: session, presentation: UUID()))
                }
                MinerCompactSettingsReadingsHub(device: current, isDemo: store.isDemo,
                    onOpenGeneral: MinerGeneralSettingsReadingsPage.isAvailable(for: current) ? openGeneral : nil,
                    onOpenPools: {
                        guard desktopModal == nil, desktopDetailDestination == route,
                              let selected = matchedDesktopESPMiner(device, session: session) else { return }
                        pushDesktopPage(.minerPools(selected, session: session, presentation: UUID()))
                    }, onOpenDisplay: MinerDisplaySettingsReadingsPage.isAvailable(for: current) ? openDisplay : nil,
                    readings: DesktopMinerSettingsReading.allCases.filter { canOpenSettingsReading($0, device: current) },
                    onOpenReading: { reading in
                        guard desktopModal == nil, desktopDetailDestination == route,
                              let selected = matchedDesktopESPMiner(device, session: session),
                              canOpenSettingsReading(reading, device: selected) else { return }
                        pushDesktopPage(.minerSettingsReading(reading, selected, session: session, presentation: UUID()))
                    })
            }
        } else {
            minerSettingsUnavailable(route)
        }
    }

    private func canOpenSettingsReading(_ reading: DesktopMinerSettingsReading, device: MinerDevice) -> Bool {
        switch reading {
        case .cooling: MinerCoolingSettingsReadingsPage.isAvailable(for: device)
        case .tuning: MinerTuningSessionView.isAvailableForDesktopReadings(device: device, store: store)
        case .avalon: MinerAvalonControlsPage.isAvailable(device: device, store: store)
        case .firmwareSettings: MinerFirmwareExtrasPage.isAvailable(device: device, store: store)
        case .firmwareUpdates: true
        case .harloTools: DesktopHarloToolsSnapshot.isAvailable(for: device)
        }
    }

    @ViewBuilder private func minerSettingsReadingPage(_ reading: DesktopMinerSettingsReading, device: MinerDevice,
                                                      session: UUID, presentation: UUID) -> some View {
        if let current = matchedDesktopESPMiner(device, session: session), canOpenSettingsReading(reading, device: current) {
            ForEach([presentation], id: \.self) { _ in
                switch reading {
                case .cooling: MinerCoolingSettingsReadingsPage(device: current, store: store)
                case .tuning: MinerTuningSessionView(device: current, store: store, showsDesktopReadings: true)
                case .avalon: MinerAvalonControlsPage(device: current, store: store)
                case .firmwareSettings: MinerFirmwareExtrasPage(device: current, store: store)
                case .firmwareUpdates: MinerFirmwareUpdatesPage(device: current, store: store)
                case .harloTools:
                    let settings = DesktopMinerSettingsSnapshot(device: current, store: store)
                    DesktopHarloToolsPage(deviceName: current.name,
                        firmwareVersion: DesktopHarloToolsSnapshot.version(settings.info?.version),
                        snapshot: store.isDemo ? nil : remainingScreenReadings.harloSnapshot(for: current))
                }
            }
        } else {
            minerSettingsUnavailable(.minerSettingsReading(reading, device, session: session, presentation: presentation))
        }
    }

    @ViewBuilder private func minerPoolsPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
        if let current = matchedDesktopESPMiner(device, session: session) {
            ForEach([presentation], id: \.self) { _ in
                MinerEssentialsPoolsView(device: current, store: store)
            }
        } else {
            minerSettingsUnavailable(.minerPools(device, session: session, presentation: presentation))
        }
    }

    private func minerSettingsUnavailable(_ route: DesktopDetailRoute) -> some View {
        DesktopWorkspaceUnavailable(title: "Miner unavailable",
            explanation: "The saved endpoint or workspace changed. Go back and select the miner again.",
            actionTitle: "Back", action: {
                if desktopDetailDestination == route { popDesktopDetail() }
            })
    }

    @ViewBuilder private func minerGeneralSettingsPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
        let route = DesktopDetailRoute.minerGeneralSettings(device, session: session, presentation: presentation)
        if let current = matchedDesktopESPMiner(device, session: session),
           MinerGeneralSettingsReadingsPage.isAvailable(for: current) {
            ForEach([presentation], id: \.self) { _ in
                MinerGeneralSettingsReadingsPage(device: current, store: store, canCheckCompatibility: readClient(for: current) != nil)
            }
        } else {
            minerSettingsUnavailable(route)
        }
    }

    @ViewBuilder private func minerDisplaySettingsPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
        let route = DesktopDetailRoute.minerDisplaySettings(device, session: session, presentation: presentation)
        if let current = matchedDesktopESPMiner(device, session: session),
           MinerDisplaySettingsReadingsPage.isAvailable(for: current) {
            ForEach([presentation], id: \.self) { _ in
                MinerDisplaySettingsReadingsPage(device: current, store: store, canCheckCompatibility: readClient(for: current) != nil)
            }
        } else {
            minerSettingsUnavailable(route)
        }
    }

    @ViewBuilder private func minerEndpointCatalogPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
        let route = DesktopDetailRoute.minerEndpointCatalog(device, session: session, presentation: presentation)
        if matchedDesktopESPMiner(device, session: session) == device {
            ForEach([presentation], id: \.self) { _ in
                MinerEndpointCatalogView(device: device, store: store, filters: $endpointFilters) { operation in
                    guard desktopModal == nil, desktopDetailDestination == route,
                          matchedDesktopESPMiner(device, session: session) == device,
                          MinerEndpointCatalogView.canOpenRead(device: device, store: store) else { return }
                    pushDesktopPage(.minerEndpointRead(device, operation: operation, session: session, presentation: UUID()))
                }
            }
        } else {
            minerEndpointUnavailable(route)
        }
    }

    @ViewBuilder private func minerEndpointReadPage(device: MinerDevice, operation: DesktopMinerEndpointRead,
                                                    session: UUID, presentation: UUID) -> some View {
        let route = DesktopDetailRoute.minerEndpointRead(device, operation: operation, session: session, presentation: presentation)
        if matchedDesktopESPMiner(device, session: session) == device,
           MinerEndpointCatalogView.canOpenRead(device: device, store: store) {
            ForEach([presentation], id: \.self) { _ in
                let client = readClient(for: device)
                let canRead: @MainActor @Sendable () -> Bool = {
                    desktopModal == nil && desktopDetailDestination == route
                        && matchedDesktopESPMiner(device, session: session) == device
                }
                DesktopMinerEndpointReadPage(device: device, store: store, operation: operation,
                    canRunRead: canRead, client: client,
                    savedStatistics: store.isDemo ? nil : remainingScreenReadings.statisticsReceipt(for: device),
                    statisticsRead: labStatisticsRead)
            }
        } else {
            minerEndpointUnavailable(route)
        }
    }

    private func minerEndpointUnavailable(_ route: DesktopDetailRoute) -> some View {
        DesktopWorkspaceUnavailable(title: "Miner unavailable",
            explanation: "The selected miner or workspace changed. Go back and reopen Endpoint explorer.",
            actionTitle: "Back", action: {
                if desktopDetailDestination == route { popDesktopDetail() }
            })
    }
    #else
    private func minerDestination(_ deviceID: UUID) -> some View {
        MinerDetailDestinationView(deviceID: deviceID, store: store, insights: insights) {
            activateSidebarDestination(.overview)
        }
        .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
    }
    #endif

    @ViewBuilder
    private var detailContent: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        switch desktopDetailDestination {
        case .sidebar(let destination):
            detailContent(for: destination)
        case .connectedPools:
            PoolStatsHubView(fleet: store, allowsExternalData: allowsDeviceConnections,
                             onAddMiner: { showingAddMiner = true },
                             onOpenPreferences: { pushDesktopDetail(.preferences) })
        case .ckPoolLookup:
            CKPoolLookupView(insights: insights, fleet: store, allowsExternalData: allowsDeviceConnections,
                             onOpenPreferences: { pushDesktopDetail(.preferences) })
        case .framePacing:
            FleetPerformanceSettingsView(monitor: performance.monitor)
        case .fleetActivity:
            FleetActivityPopup(store: store, allowsPreferenceChanges: allowsDeviceConnections)
        case .alerts(let kind):
            alertRoster(kind)
        case .minerAlert(let kind, let device, let isDemo, let presentation):
            alertEditor(kind, device: device, isDemo: isDemo, presentation: presentation)
        case .minerLocalManagement(let action, let device, let session, let presentation):
            minerManagementPage(action, device: device, session: session, presentation: presentation)
        case .minerCompatibility(let device, let session, let presentation):
            minerCompatibilityPage(device: device, session: session, presentation: presentation)
        case .minerSettingsHub(let device, let session, let presentation):
            minerSettingsHubPage(device: device, session: session, presentation: presentation)
        case .minerGeneralSettings(let device, let session, let presentation):
            minerGeneralSettingsPage(device: device, session: session, presentation: presentation)
        case .minerPools(let device, let session, let presentation):
            minerPoolsPage(device: device, session: session, presentation: presentation)
        case .minerDisplaySettings(let device, let session, let presentation):
            minerDisplaySettingsPage(device: device, session: session, presentation: presentation)
        case .minerSettingsReading(let reading, let device, let session, let presentation):
            minerSettingsReadingPage(reading, device: device, session: session, presentation: presentation)
        case .minerEndpointCatalog(let device, let session, let presentation):
            minerEndpointCatalogPage(device: device, session: session, presentation: presentation)
        case .minerEndpointRead(let device, let operation, let session, let presentation):
            minerEndpointReadPage(device: device, operation: operation, session: session, presentation: presentation)
        case .minerDiagnostics(let device, let isDemo, let session, let presentation):
            minerDiagnosticsPage(device: device, isDemo: isDemo, session: session, presentation: presentation)
        case .firmwareTelemetry(let deviceID):
            if let device = store.visibleDevices.first(where: { $0.id == deviceID }) {
                MinerFirmwareTelemetryPage(device: device, store: store)
            } else {
                DesktopWorkspaceUnavailable(title: "Miner unavailable",
                    explanation: "The selected miner is no longer visible in this workspace.",
                    actionTitle: "Return to fleet", action: { activateSidebarDestination(.overview) })
            }
        }
        #else
        detailContent(for: sidebarSelection ?? .overview)
        #endif
    }

    @ViewBuilder
    private func detailContent(for destination: FleetSidebarDestination) -> some View {
        switch destination {
        case .overview:
            #if HASHFLEET_DESKTOP_ADAPTER
            DashboardView(store: store, insights: insights, searchText: $overviewSearch,
                          onSelectSidebarDestination: activateSidebarDestination,
                          requestAddMiner: { showingAddMiner = true },
                          requestMinerActions: openDesktopMinerActions,
                          requestMinerSettings: openOverviewMinerSettings,
                          allowsSavedHistory: allowsDeviceConnections)
            #else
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
            #endif
        #if HASHFLEET_DESKTOP_ADAPTER
        case .miner(let deviceID):
            MinerDetailDestinationView(deviceID: deviceID, store: store, insights: insights,
                allowsSavedHistory: allowsDeviceConnections,
                allowsExternalData: allowsDeviceConnections,
                onOpenFirmwareTelemetry: { pushDesktopPage(.firmwareTelemetry(deviceID)) },
                onOpenDiagnostics: openDesktopDiagnostics,
                onOpenCompatibility: openDesktopCompatibility,
                onOpenGeneralSettings: openDesktopGeneralSettings,
                onOpenMinerSettings: openDesktopMinerSettings,
                onOpenEndpointExplorer: openDesktopEndpointExplorer,
                onOpenLocalManagement: allowsLocalChanges ? openDesktopMinerManagement : nil) {
                activateSidebarDestination(.overview)
            }
        case .energy:
            FleetEnergyView(store: store, allowsSavedTelemetry: allowsDeviceConnections,
                            onOpenTelemetryPreferences: { pushDesktopDetail(.preferences) })
        case .network:
            NetworkInsightsView(fleet: store, insights: insights, allowsExternalData: allowsDeviceConnections,
                                onOpenPreferences: { pushDesktopDetail(.preferences) },
                                onOpenConnectedPools: { pushDesktopPage(.connectedPools) },
                                onOpenCKPoolLookup: { pushDesktopPage(.ckPoolLookup) })
        case .achievements:
            let devices = FleetReleaseFeatures.visibleDevices(store.isDemo ? store.savedDevices : store.devices)
            MiningAchievementsView(devices: devices, database: allowsDeviceConnections && !devices.isEmpty ? .shared : nil)
        case .reports:
            desktopReports
        case .backup:
            desktopBackup
        case .monitoring:
            MonitoringSettingsView(store: store, onOpenDestination: pushDesktopDetail,
                                   onOpenFramePacing: { pushDesktopPage(.framePacing) },
                                   onOpenFleetActivity: { pushDesktopPage(.fleetActivity) },
                                   onOpenTemperatureAlerts: { pushDesktopPage(.alerts(.temperature)) },
                                   onOpenPowerAlerts: { pushDesktopPage(.alerts(.power)) },
                                   showPoolIconDemo: { activateSidebarDestination(.overview) },
                                   onOpenFeatureTour: openDesktopTour,
                                   allowsLocalNotificationPreferences: allowsLocalChanges)
        case .preferences:
            FleetPreferencesView(preferences: store.preferences, store: store,
                                 allowsPersistentTelemetry: allowsDeviceConnections)
        case .about:
            AboutView(store: store, onOpenSupport: { pushDesktopDetail(.support) })
        case .support:
            DeveloperSupportView()
        #else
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
        #endif
        }
    }
}
