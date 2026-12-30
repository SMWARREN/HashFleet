#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import HashFleetCore
import SwiftCrossUI

struct DesktopHarloToolsPage: View {
    let deviceName: String
    let firmwareVersion: String?
    let snapshot: DesktopHarloToolsSnapshot?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Harlo OS tools")
                    .desktopTextAccessibility(id: "harlo.title", isHeading: true)
                    .fleetFont(.title2, weight: .bold)
                    .fleetOverviewInk(FleetTheme.ink)
                Text(deviceName)
                    .desktopTextAccessibility(id: "harlo.miner")
                    .fleetFont(.subheadline)
                    .fleetOverviewInk(FleetTheme.secondary)
                Text(snapshot.map { "Read-only tool snapshot · Captured \($0.capturedAt.formatted())" }
                     ?? "No saved tool readings. Installed firmware comes from the miner snapshot.")
                    .desktopTextAccessibility(id: "harlo.source")
                    .fleetFont(.footnote)
                    .fleetOverviewInk(FleetTheme.secondary)

                group("Firmware updates") {
                    reading("Installed firmware", firmwareVersion ?? "Unknown", id: "firmware.installed")
                    reading("Update available", known(snapshot?.updateAvailable), id: "updates.available")
                    reading("Available version", snapshot?.updateVersion ?? "Unknown", id: "updates.version")
                }

                group("Device & automation") {
                    reading("Clock synchronized", known(snapshot?.clockSynchronized), id: "time.synchronized", sectionID: "time")
                    reading("Schedules", snapshot?.scheduleCount.map { String($0) } ?? "Unknown", id: "schedules.count", sectionID: "schedules")
                    reading("Automatic lighting", known(snapshot?.lightingEnabled), id: "lighting.enabled", sectionID: "lighting")
                }

                group("Connections") {
                    reading("Network", "Unknown", id: "network.status", sectionID: "network")
                    reading("Wi-Fi", "Unknown", id: "wifi.status", sectionID: "wifi")
                    reading("Nearby miners", snapshot?.nearbyMinerCount.map { String($0) } ?? "Unknown", id: "fleet.count", sectionID: "fleet")
                }

                group("Integrations") {
                    reading("Discord alerts configured", known(snapshot?.discordConfigured), id: "alerts.configured", sectionID: "alerts")
                    reading("Matter plug configured", known(snapshot?.matterConfigured), id: "matter.configured", sectionID: "matter")
                    reading("Matter plug power", snapshot?.matterPowerWatts.map { String(format: "%.1f W", $0) } ?? "Unknown", id: "matter.power")
                }

                group("Maintenance") {
                    Text("No read-only maintenance readings are available.")
                        .desktopTextAccessibility(id: "harlo.maintenance.status")
                        .fleetFont(.subheadline)
                        .fleetOverviewInk(FleetTheme.secondary)
                }
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .background(FleetTheme.canvas)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        MinerControlsCard {
            MinerControlsHeader(title: title, subtitle: "Reported read-only values", symbol: "info.circle")
            content()
        }
    }

    private func reading(_ label: String, _ value: String, id: String, sectionID: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .desktopTextAccessibility(id: "harlo.section.\(sectionID ?? id)")
                .fleetFont(.subheadline)
                .fleetOverviewInk(FleetTheme.secondary)
            Text(value)
                .desktopTextAccessibility(id: "harlo.\(id)", spokenText: "\(label), \(value)")
                .fleetFont(.body, weight: .semibold)
                .fleetOverviewInk(FleetTheme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func known(_ value: Bool?) -> String {
        guard let value else { return "Unknown" }
        return value ? "Yes" : "No"
    }
}
#else
import SwiftUI
import HashFleetCore

/// Harlo OS extras from the published local API: updates, time, schedules, lighting,
/// Discord alerts, Matter power plug, network, LAN fleet, web logs and factory reset.
/// Every write is a single request; destructive ones always confirm.
struct MinerHarloToolsPage: View {
    let device: MinerDevice
    @Bindable var store: FleetStore

    @State var updates: [String: JSONValue] = [:]
    @State var time: [String: JSONValue] = [:]
    @State var schedules: [[String: JSONValue]] = []
    @State var lighting: [String: JSONValue] = [:]
    @State var discord: [String: JSONValue] = [:]
    @State var matter: [String: JSONValue] = [:]
    @State var network: [String: JSONValue] = [:]
    @State var fleet: [String: JSONValue] = [:]

    @State var ntpServer = ""
    @State var timezone = ""
    @State var webhook = ""
    @State var alertsEnabled = false
    @State var cooldown = 300
    @State var plugCode = ""
    @State var plugAddress = ""
    @State var minerName = ""
    @State var wifiSSID = ""
    @State var wifiPassword = ""
    @State var wifiNetworks: [String] = []

    @State var schedSlot = 1
    @State var schedTime = "21:00"
    @State var schedDays: Set<Int> = [1, 2, 3, 4, 5]
    @State var schedKind = 0
    @State var schedFreq = 500
    @State var schedMV = 1150
    @State var schedFan = 60

    @State var busy = false
    @State var activeLoads = 0
    @State var expandedTool: Tool?
    @State var message: String?
    @State var failure: String?
    @State var confirm: ConfirmAction?
    @State var confirmedAction: ConfirmAction?
    @Environment(\.dynamicTypeSize) var textSize

    #if DEBUG
    init(device: MinerDevice, store: FleetStore) {
        self.device = device
        self.store = store
    }

    /// Seeds loaded Harlo data so tests render the populated cards without contacting a miner.
    init(device: MinerDevice, store: FleetStore, preview: HarloPreview) {
        self.device = device
        self.store = store
        _updates = State(initialValue: preview.updates)
        _time = State(initialValue: preview.time)
        _schedules = State(initialValue: preview.schedules)
        _lighting = State(initialValue: preview.lighting)
        _discord = State(initialValue: preview.discord)
        _matter = State(initialValue: preview.matter)
        _network = State(initialValue: preview.network)
        _fleet = State(initialValue: preview.fleet)
        _wifiNetworks = State(initialValue: preview.wifiNetworks)
        _message = State(initialValue: preview.message)
        _failure = State(initialValue: preview.failure)
        _minerName = State(initialValue: preview.minerName)
        _ntpServer = State(initialValue: preview.ntpServer)
        _timezone = State(initialValue: preview.timezone)
        _webhook = State(initialValue: preview.webhook)
        _plugCode = State(initialValue: preview.plugCode)
        _plugAddress = State(initialValue: preview.plugAddress)
        _wifiSSID = State(initialValue: preview.wifiSSID)
    }
    #endif

    struct ConfirmAction: Identifiable {
        let id = UUID()
        let title: String
        let buttonTitle: String
        let symbol: String
        let detail: String
        var showsVersions = false
        var installedVersion: String?
        var updateVersion: String?
        let run: () async throws -> Void
    }

    var client: HarloOSClient {
        HarloOSClient(adapter: MinerFirmwareAdapter(device: device, session: store.session))
    }
    var usesColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }
    var controlsDisabled: Bool { busy || confirmedAction != nil || store.isDemo }
    static let dayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    static let scheduleKinds = ["Stop mining", "Start mining", "Reboot", "Tuning", "Fan speed", "Display on", "Display off"]

    enum Tool: String {
        case name, time, schedules, lighting, network, wifi, fleet, alerts, matter, maintenance
    }

    private var deviceTools: [Tool] {
        lighting["zones"] == nil ? [.name, .time, .schedules] : [.name, .time, .schedules, .lighting]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HarloToolsMasthead(deviceName: device.name, isDemo: store.isDemo)
                HarloToolsFeedback(busy: busy, isLoading: activeLoads > 0, message: message, failure: failure)
                updatesCard.disabled(controlsDisabled)
                HarloToolGroup("Device & automation", tools: deviceTools, isWide: usesColumns, expanded: expandedTool) { toolPanel($0) }
                HarloToolGroup("Connections", tools: [.network, .wifi, .fleet], isWide: usesColumns, expanded: expandedTool) { toolPanel($0) }
                HarloToolGroup("Integrations", tools: [.alerts, .matter], isWide: usesColumns, expanded: expandedTool) { toolPanel($0) }
                toolPanel(.maintenance)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(FleetTheme.canvas)
        .navigationTitle("Harlo OS")
        .navigationBarTitleDisplayMode(.inline)
        .tint(FleetTheme.accent)
        .fleetPerformanceScreen("Harlo OS tools")
        .task { await load() }
        .refreshable { await load() }
        .sheet(item: $confirm, onDismiss: performConfirmedAction) { action in
            MinerHarloCommandReview(device: device, action: action) {
                confirmedAction = action
            }
        }
    }
}
#endif
