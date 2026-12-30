#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

extension FleetSplitView {
    #if !HASHFLEET_DESKTOP_ADAPTER
    func minerDestination(_ deviceID: UUID) -> some View {
        MinerDetailDestinationView(deviceID: deviceID, store: store, insights: insights) {
            activateSidebarDestination(.overview)
        }
        .fleetDesktopBranding(sidebarVisible: columnVisibility != .detailOnly)
    }
    #endif

    @ViewBuilder
    var detailContent: some View {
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

    #if HASHFLEET_DESKTOP_ADAPTER
    @ViewBuilder
    func detailContent(for destination: FleetSidebarDestination) -> some View {
        switch destination {
        case .overview:
            DashboardView(store: store, insights: insights, searchText: $overviewSearch,
                          onSelectSidebarDestination: activateSidebarDestination,
                          requestAddMiner: { showingAddMiner = true },
                          requestMinerActions: openDesktopMinerActions,
                          requestMinerSettings: openOverviewMinerSettings,
                          allowsSavedHistory: allowsDeviceConnections)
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
                onOpenLocalManagement: allowsLocalChanges ? openDesktopMinerManagement : nil,
                onReturnToFleet: { activateSidebarDestination(.overview) }
            )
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
        }
    }
    #else
    @ViewBuilder
    func detailContent(for destination: FleetSidebarDestination) -> some View {
        switch destination {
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
    #endif
}
