#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

extension FleetSplitView {
    #if HASHFLEET_DESKTOP_ADAPTER
    var desktopReports: some View {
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

    var desktopBackup: FleetBackupView {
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

    @ViewBuilder func alertRoster(_ kind: DesktopAlertKind) -> some View {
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

    @ViewBuilder func alertEditor(
        _ kind: DesktopAlertKind,
        device: MinerDevice,
        isDemo: Bool,
        presentation: UUID
    ) -> some View {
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

    @ViewBuilder func minerManagementPage(
        _ action: MinerLocalManagementAction,
        device: MinerDevice,
        session: UUID,
        presentation: UUID
    ) -> some View {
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

    @ViewBuilder func minerDiagnosticsPage(
        device: MinerDevice, isDemo: Bool,
        session: UUID, presentation: UUID
    ) -> some View {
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

    @ViewBuilder func minerCompatibilityPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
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

    @ViewBuilder func minerSettingsHubPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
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

    @ViewBuilder func minerSettingsReadingPage(
        _ reading: DesktopMinerSettingsReading,
        device: MinerDevice,
        session: UUID,
        presentation: UUID
    ) -> some View {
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

    @ViewBuilder func minerPoolsPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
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

    @ViewBuilder func minerGeneralSettingsPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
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

    @ViewBuilder func minerDisplaySettingsPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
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

    @ViewBuilder func minerEndpointCatalogPage(device: MinerDevice, session: UUID, presentation: UUID) -> some View {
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

    @ViewBuilder func minerEndpointReadPage(
        device: MinerDevice, operation: DesktopMinerEndpointRead,
        session: UUID, presentation: UUID
    ) -> some View {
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
    #endif
}
