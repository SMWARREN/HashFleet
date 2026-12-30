#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import HashFleetCore
import Observation

/// Owns one monitoring session per mounted workspace. It reconciles the shared store on inventory,
/// demo, and preference changes, not on every live reading or view update.
@MainActor
final class DesktopFleetRuntime {
    // View state keeps this non-observable service alive without subscribing to internal tasks.
    struct Holder {
        let runtime: DesktopFleetRuntime
        init(_ runtime: DesktopFleetRuntime) { self.runtime = runtime }
    }

    let store: FleetStore
    let insights: MiningInsightsStore
    var allowsDeviceConnections: Bool { offline == nil && !isOriginalMinerLab }
    var addMinerFixture: DesktopAddMinerFixture? { offline?.addMiner ?? originalMinerAdd }
    var fixtureReadClient: (@Sendable (MinerDevice) -> MinerAPIClient?)? { offline?.fixtureReadClient }
    var isAcceptanceFixture: Bool { offline?.isAcceptanceFixture == true || isOriginalMinerLab }
    var allowsLocalFixturePreferences: Bool { offline?.allowsLocalFixturePreferences == true }
    var fileAcceptanceScope: DesktopFileAcceptanceScope? { offline?.fileAcceptanceScope }

    private let offline: DesktopDemoResources?
    private let originalMinerAdd: DesktopAddMinerFixture?
    var isOriginalMinerLab: Bool { originalMinerAdd != nil }
    private let pruneReadings: (@MainActor (Int) async -> Void)?
    private var mountID: UUID?
    private var configuration: Configuration?
    private var monitoring: Task<Void, Never>?
    private var maintenance: Task<Void, Never>?
    private var maintenanceID: UUID?
    private var lastRetention: Int?

    convenience init() {
        let defaults = UserDefaults(suiteName: "app.hashfleet.windows") ?? .standard
        self.init(store: FleetStore(defaults: defaults), insights: MiningInsightsStore(),
                  pruneReadings: { days in await MinerTelemetryDatabase.shared.pruneOldReadings(olderThan: days) })
    }

    convenience init(offline: DesktopDemoResources) {
        self.init(store: offline.store, insights: offline.insights, offline: offline)
    }

    init(store: FleetStore, insights: MiningInsightsStore, offline: DesktopDemoResources? = nil,
         originalMinerAdd: DesktopAddMinerFixture? = nil,
         pruneReadings: (@MainActor (Int) async -> Void)? = nil) {
        self.store = store
        self.insights = insights
        self.offline = offline
        self.originalMinerAdd = originalMinerAdd
        self.pruneReadings = pruneReadings
        insights.setDemo(store.isDemo)
    }

    func start() {
        guard mountID == nil else { return }
        let id = UUID()
        mountID = id
        reconcile(id)
    }

    func stop() {
        guard mountID != nil else { return }
        mountID = nil
        configuration = nil
        lastRetention = nil
        stopMaintenance()
        monitoring?.cancel()
        monitoring = nil
        store.cancelRefresh()
        insights.cancel()
    }

    private func reconcile(_ id: UUID) {
        guard id == mountID else { return }
        let next = withObservationTracking {
            Configuration(devices: store.visibleDevices.map(DeviceIdentity.init),
                          realtime: store.preferences.realtimeMonitoring, demo: store.isDemo,
                          externalData: store.preferences.externalDataEnabled,
                          retention: store.preferences.telemetryStorageEnabled
                            ? store.preferences.telemetryRetention.days : nil)
        } onChange: { [weak self] in
            // Observation fires before the mutation is committed. Re-read on the next main-actor turn.
            Task { @MainActor [weak self] in self?.reconcile(id) }
        }
        let previous = configuration
        configuration = next
        insights.setDemo(next.demo)
        if previous?.externalData == true, !next.externalData, !next.demo { insights.cancel() }

        if next.demo != previous?.demo || next.devices != previous?.devices || next.realtime != previous?.realtime {
            monitoring?.cancel()
            monitoring = nil
            store.cancelRefresh()
            if isOriginalMinerLab, !next.demo, !next.devices.isEmpty {
                // Only the injected HTTP reader runs here. The production monitor also opens
                // WebSockets and reads scoreboards, neither of which is part of this lab.
                monitoring = Task { [weak store] in
                    while let store, !Task.isCancelled {
                        await store.refresh()
                        do { try await Task.sleep(for: FleetStore.httpPollInterval) } catch { return }
                    }
                }
            } else if allowsDeviceConnections, !next.demo, !next.devices.isEmpty {
                monitoring = Task { [weak store] in await store?.runMonitoring() }
            }
        }
        reconcileMaintenance(retention: allowsDeviceConnections && !next.demo ? next.retention : nil)
    }

    private func reconcileMaintenance(retention: Int?) {
        guard retention != lastRetention else { return }
        lastRetention = retention
        stopMaintenance()
        guard let retention, let pruneReadings else { return }
        let id = UUID()
        maintenanceID = id
        maintenance = Task { [weak self] in
            // Let the workspace mount and the store finish its first meaningful state changes.
            await Task.yield()
            while !Task.isCancelled {
                guard self?.maintenanceID == id else { return }
                await pruneReadings(retention)
                do { try await Task.sleep(for: .seconds(86_400)) } catch { return }
            }
        }
    }

    private func stopMaintenance() {
        maintenanceID = nil
        maintenance?.cancel()
        maintenance = nil
    }

    private struct DeviceIdentity: Equatable {
        let id: UUID
        let address: String
        let kind: MinerDevice.Kind

        init(_ device: MinerDevice) {
            id = device.id
            address = device.address
            kind = device.kind
        }
    }

    private struct Configuration {
        let devices: [DeviceIdentity]
        let realtime: Bool
        let demo: Bool
        let externalData: Bool
        let retention: Int?
    }
}
#endif
