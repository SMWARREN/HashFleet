#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
import Foundation
import HashFleetCore

/// The desktop detail shares the original status, history and local inventory management.
/// It deliberately exposes no hardware-setting writes.
struct MinerDetailView: View {
    let device: MinerDevice
    @Bindable var store: FleetStore
    var insights: MiningInsightsStore?
    var liveConnectionError: String?
    var isLive: Bool
    let allowsSavedHistory: Bool
    let allowsExternalData: Bool
    let onOpenFirmwareTelemetry: (@MainActor @Sendable () -> Void)?
    let onOpenDiagnostics: (@MainActor @Sendable () -> Void)?
    let onOpenCompatibility: (@MainActor @Sendable () -> Void)?
    let onOpenGeneralSettings: (@MainActor @Sendable () -> Void)?
    let onOpenMinerSettings: (@MainActor @Sendable () -> Void)?
    let onOpenEndpointExplorer: (@MainActor @Sendable () -> Void)?
    let onOpenLocalManagement: (@MainActor @Sendable (MinerLocalManagementAction) -> Void)?
    @State var showsCooling = false
    @State private var singleColumn = false
    @Environment(\.desktopTextScale) private var textScale

    private var currentDevice: MinerDevice {
        store.devices.first(where: { $0.id == device.id }) ?? device
    }

    private var currentSnapshot: MinerSnapshot? {
        store.snapshot(for: device.id)
    }

    init(
        device: MinerDevice,
        store: FleetStore,
        insights: MiningInsightsStore? = nil,
        liveConnectionError: String? = nil,
        isLive: Bool = false,
        allowsSavedHistory: Bool = false,
        allowsExternalData: Bool = false,
        onOpenFirmwareTelemetry: (@MainActor @Sendable () -> Void)? = nil,
        onOpenDiagnostics: (@MainActor @Sendable () -> Void)? = nil,
        onOpenCompatibility: (@MainActor @Sendable () -> Void)? = nil,
        onOpenGeneralSettings: (@MainActor @Sendable () -> Void)? = nil,
        onOpenMinerSettings: (@MainActor @Sendable () -> Void)? = nil,
        onOpenEndpointExplorer: (@MainActor @Sendable () -> Void)? = nil,
        onOpenLocalManagement: (@MainActor @Sendable (MinerLocalManagementAction) -> Void)? = nil
    ) {
        self.device = device
        self.store = store
        self.insights = insights
        self.liveConnectionError = liveConnectionError
        self.isLive = isLive
        self.allowsSavedHistory = allowsSavedHistory
        self.allowsExternalData = allowsExternalData
        self.onOpenFirmwareTelemetry = onOpenFirmwareTelemetry
        self.onOpenDiagnostics = onOpenDiagnostics
        self.onOpenCompatibility = onOpenCompatibility
        self.onOpenGeneralSettings = onOpenGeneralSettings
        self.onOpenMinerSettings = onOpenMinerSettings
        self.onOpenEndpointExplorer = onOpenEndpointExplorer
        self.onOpenLocalManagement = onOpenLocalManagement
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if currentDevice.kind != .xmrig {
                    HStack {
                        if store.isDemo {
                            Text("Demo · read only").fleetFont(.caption, weight: .semibold).foregroundColor(FleetTheme.accent)
                        }
                        Spacer()
                        if textScale < 1.5 {
                            DesktopMinerPill(title: singleColumn ? "1 column" : "2 columns", id: "detail.macColumns", glyph: .columns) {
                                singleColumn.toggle()
                            }
                        }
                    }
                }
                MinerOverviewCard(
                    device: currentDevice,
                    snapshot: currentSnapshot,
                    isDemo: store.isDemo,
                    isLive: isLive,
                    liveConnectionError: liveConnectionError,
                    marketData: insights?.coinMarkets ?? [:],
                    detailHero: currentDevice.kind != .xmrig
                )
                .fleetOverviewID("detail.readings")

                FleetHistoryCard(
                    devices: [currentDevice],
                    snapshots: store.snapshots(for: [device.id]),
                    isDemo: store.isDemo,
                    initialDisplay: .miners,
                    isMinerDetail: true,
                    dashboardMode: store.preferences.dashboardMode,
                    numberFirst: currentDevice.kind != .xmrig,
                    allowsSavedHistory: allowsSavedHistory
                )
                .fleetOverviewID("detail.history")

                if let info = currentSnapshot?.info {
                    if currentDevice.kind != .xmrig {
                        DesktopMinerActivity(history: currentSnapshot?.history ?? [])
                        desktopReadingCards(info, columns: singleColumn || textScale >= 1.5 ? 1 : 2)
                    }
                    if let onOpenFirmwareTelemetry {
                        DesktopMinerLink(title: "Firmware telemetry", subtitle: "ASIC hashrate and pool connection",
                                         id: "detail.firmwareTelemetry.open", icon: .network, action: onOpenFirmwareTelemetry)
                    } else {
                        firmwareTelemetryView(info)
                    }
                    if let onOpenDiagnostics, currentDevice.kind != .xmrig {
                        DesktopMinerLink(title: "Diagnostics", subtitle: "Clocks, cooling, energy and pool state",
                                         id: "detail.diagnostics", icon: .controls, action: onOpenDiagnostics)
                    }
                    if currentDevice.kind != .xmrig {
                        coolingCard(info).fleetTourTarget("guide.cooling")
                    }
                    identity(info).fleetCard(padding: 16)
                    poolsSection
                } else {
                    Text("Firmware readings, identity, and pool configuration are unavailable until a snapshot is stored.")
                        .fleetOverviewID("detail.readOnlySectionsUnavailable")
                }

                #if DEBUG
                if let lab = store.virtualSettings, !store.isDemo, lab.permits(currentDevice) {
                    VirtualSettingsPanel(lab: lab, store: store, device: currentDevice)
                }
                #endif
                settingsLinks
                fleetManagementControls

                Text("Device-setting changes are not available on Windows yet.")
                    .fleetFont(.caption)
                    .foregroundColor(FleetTheme.secondary)
                    .desktopSidebarText(id: "detail.controlsUnavailable")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetPageContainer(compactMaxWidth: FleetLayout.compactDetailWidth)
        }
        .background(FleetTheme.canvas)
    }

    @ViewBuilder private var settingsLinks: some View {
        if let onOpenMinerSettings, currentDevice.kind == .espMiner {
            DesktopMinerLink(title: "Miner settings", subtitle: "Opens settings for review. No change is sent.",
                             id: "detail.previewControls.settings", icon: .settings, action: onOpenMinerSettings)
                .fleetTourTarget("guide.minerSettings")
        }
        if let onOpenGeneralSettings, MinerGeneralSettingsReadingsPage.isAvailable(for: currentDevice) {
            DesktopMinerLink(title: "General settings", subtitle: "Read the reported hostname and on-device history interval.",
                             id: "detail.generalSettings", icon: .settings, action: onOpenGeneralSettings)
        }
        if let onOpenCompatibility, currentDevice.kind == .espMiner {
            DesktopMinerLink(title: "Check compatibility", subtitle: "Review which read-only firmware endpoints are supported.",
                             id: "detail.compatibility", icon: .check, action: onOpenCompatibility)
        }
        if let onOpenEndpointExplorer, currentDevice.kind == .espMiner {
            DesktopMinerLink(title: "Endpoint explorer", subtitle: "Browse operations and inspect supported read-only firmware requests.",
                             id: "detail.endpointExplorer", icon: .find, action: onOpenEndpointExplorer)
        }
    }
}
#endif
