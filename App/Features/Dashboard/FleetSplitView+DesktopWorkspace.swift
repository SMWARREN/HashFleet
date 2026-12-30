#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

extension FleetSplitView {
    #if HASHFLEET_DESKTOP_ADAPTER
    var desktopWorkspace: some View {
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

    func openDesktopTour(_ essentials: Bool) {
        guard desktopTour == nil, desktopModal == nil, desktopDetailDestination == .sidebar(.monitoring),
              !store.isGuidedDemo else { return }
        desktopTour = FleetTourLessonSession(showsEssentialsWalkthrough: essentials)
    }

    func closeDesktopTour(_ session: FleetTourLessonSession) {
        guard desktopTour?.id == session.id else { return }
        discardDesktopTour()
        if allowsLocalChanges, !store.isDemo { store.preferences.hasSeenFeatureTour = true }
    }

    func discardDesktopTour() {
        desktopTour?.close()
        desktopTour = nil
    }

    func tourSuppression(for session: FleetTourLessonSession) -> Binding<Bool>? {
        guard allowsLocalChanges, !store.isDemo else { return nil }
        return Binding(get: { store.preferences.suppressFeatureTour }, set: { suppressed in
            guard desktopTour?.id == session.id, !session.isClosed, !store.isDemo else { return }
            store.preferences.suppressFeatureTour = suppressed
        })
    }

    var desktopDetailDestination: DesktopDetailRoute {
        desktopDetailPath.last ?? .sidebar(sidebarSelection ?? .overview)
    }

    var showingAddMiner: Bool {
        get {
            if case .addMiner = desktopModal { return true }
            return false
        }
        nonmutating set {
            if newValue, desktopModal == nil, desktopTour == nil { desktopModal = .addMiner(UUID()) }
            if !newValue, showingAddMiner { desktopModal = nil }
        }
    }

    var desktopModalBinding: Binding<Bool> {
        let presentation = desktopModal?.id
        return Binding(get: { desktopModal != nil }, set: { presented in
            guard !presented, desktopModal?.id == presentation else { return }
            if case .dashboardWelcome(let id) = desktopModal { finishDesktopDashboardChoice(nil, presentation: id) }
            desktopModal = nil
        })
    }

    var canOfferDesktopDashboardChoice: Bool {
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

    @ViewBuilder var desktopModalContent: some View {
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

    func openDesktopMinerActions(setExpanded: @escaping @MainActor @Sendable (Bool) -> Void) {
        guard desktopModal == nil, desktopTour == nil, desktopDetailDestination == .sidebar(.overview) else { return }
        desktopModal = .minerActions(UUID(), setExpanded: setExpanded)
    }

    func presentBulkRemoval() {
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

    var performanceScreenName: String {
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

    func pushDesktopDetail(_ destination: FleetSidebarDestination) {
        pushDesktopPage(.sidebar(destination))
    }

    func pushDesktopPage(_ route: DesktopDetailRoute) {
        guard desktopTour == nil, route != desktopDetailDestination else { return }
        desktopModal = nil
        desktopDetailPath.append(route)
    }

    func openDesktopDiagnostics(_ device: MinerDevice, isDemo: Bool, session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              matchesDiagnosticsDevice(device, isDemo: isDemo, session: session),
              store.snapshot(for: device.id)?.info != nil else { return }
        pushDesktopPage(.minerDiagnostics(device, isDemo: isDemo, session: session, presentation: UUID()))
    }

    func matchesDiagnosticsDevice(_ device: MinerDevice, isDemo: Bool, session: UUID) -> Bool {
        guard store.inventorySessionID == session, isDemo == store.isDemo, device.kind != .xmrig else { return false }
        let matches = store.visibleDevices.filter { $0.id == device.id }
        return matches.count == 1 && matches.first == device
    }

    func matchedDesktopESPMiner(_ device: MinerDevice, session: UUID) -> MinerDevice? {
        guard store.inventorySessionID == session, device.kind == .espMiner else { return nil }
        let matches = store.visibleDevices.filter { $0.id == device.id }
        guard matches.count == 1, let current = matches.first,
              current.kind == device.kind, current.address == device.address else { return nil }
        return current
    }

    func openDesktopCompatibility(_ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              let current = matchedDesktopESPMiner(device, session: session) else { return }
        pushDesktopPage(.minerCompatibility(current, session: session, presentation: UUID()))
    }

    func openDesktopGeneralSettings(_ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              let current = matchedDesktopESPMiner(device, session: session),
              MinerGeneralSettingsReadingsPage.isAvailable(for: current) else { return }
        pushDesktopPage(.minerGeneralSettings(current, session: session, presentation: UUID()))
    }

    func openOverviewMinerSettings(_ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.overview),
              let current = matchedDesktopESPMiner(device, session: session) else { return }
        pushDesktopPage(.minerSettingsHub(current, session: session, presentation: UUID()))
    }

    func openDesktopMinerSettings(_ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              let current = matchedDesktopESPMiner(device, session: session) else { return }
        pushDesktopPage(.minerSettingsHub(current, session: session, presentation: UUID()))
    }

    func openDesktopEndpointExplorer(_ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              matchedDesktopESPMiner(device, session: session) == device else { return }
        endpointFilters = .init()
        pushDesktopPage(.minerEndpointCatalog(device, session: session, presentation: UUID()))
    }

    func canManage(_ device: MinerDevice, session: UUID) -> Bool {
        allowsLocalChanges && !store.isDemo && store.inventorySessionID == session
            && store.visibleDevices.contains(device) && store.devices.filter { $0.id == device.id }.count == 1
    }

    func openDesktopMinerManagement(_ action: MinerLocalManagementAction, _ device: MinerDevice, _ session: UUID) {
        guard desktopModal == nil, desktopDetailDestination == .sidebar(.miner(device.id)),
              canManage(device, session: session) else { return }
        pushDesktopPage(.minerLocalManagement(action, device, session: session, presentation: UUID()))
    }

    func popDesktopDetail() {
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
}
