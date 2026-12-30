#if HASHFLEET_DESKTOP_ADAPTER
@_spi(Backends) import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

/// Public statistics grouped by configured pool account across the connected fleet.
struct PoolStatsHubView: View {
    let fleet: FleetStore
    @State var store: ConnectedPoolsStore
    let allowsExternalData: Bool
    let onAddMiner: (@MainActor @Sendable () -> Void)?
    let onOpenPreferences: (@MainActor @Sendable () -> Void)?
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.window) private var window
    @Environment(\.scenePhase) private var desktopScenePhase
    @Environment(\.desktopTextScale) private var desktopTextScale
    @State private var desktopNow = Date()
    #else
    @State var showingAddMiner = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    #endif

    init(
        fleet: FleetStore,
        store: ConnectedPoolsStore? = nil,
        allowsExternalData: Bool = false,
        onAddMiner: (@MainActor @Sendable () -> Void)? = nil,
        onOpenPreferences: (@MainActor @Sendable () -> Void)? = nil
    ) {
        self.fleet = fleet
        self.allowsExternalData = allowsExternalData
        self.onAddMiner = onAddMiner
        self.onOpenPreferences = onOpenPreferences
        #if HASHFLEET_DESKTOP_ADAPTER
        _store = State(wrappedValue: store ?? ConnectedPoolsStore(session: fleet.session))
        #else
        _store = State(initialValue: store ?? ConnectedPoolsStore())
        #endif
    }

    var externalDataEnabled: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        allowsExternalData && fleet.preferences.externalDataEnabled
        #else
        fleet.preferences.externalDataEnabled
        #endif
    }

    var isAccessibilitySize: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        desktopTextScale >= FleetTypography.expandedTextScale
        #else
        typeSize.isAccessibilitySize
        #endif
    }

    var loadsResults: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        fleet.isDemo || externalDataEnabled
        #else
        externalDataEnabled
        #endif
    }

    func entries(at now: Date) -> [PoolStatsHubEntry] {
        let memberships = fleet.devices.flatMap { device -> [PoolStatsHubEntry.Membership] in
            guard let snapshot = fleet.snapshots[device.id],
                  snapshot.error == nil,
                  let info = snapshot.info,
                  let date = snapshot.updatedAt,
                  fleet.isDemo || (-60...300).contains(now.timeIntervalSince(date))
            else { return [] }
            return ConfiguredMiningPool.resolve(info: info).map {
                PoolStatsHubEntry.Membership(deviceID: device.id, minerName: device.name, pool: $0)
            }
        }
        return PoolStatsHubEntry.grouped(memberships)
    }

    // MARK: - Body

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        pageContent(now: desktopNow)
            .task {
                while !Task.isCancelled {
                    desktopNow = .now
                    do { try await Task.sleep(for: .seconds(15)) } catch { return }
                }
            }
            .task(id: loadIdentity) { await refreshWhileActive() }
            .onChange(of: loadsResults) { if !loadsResults { store.clear() } }
            .onDisappear { store.clear() }
            .background(FleetTheme.canvas)
            .foregroundColor(FleetTheme.ink)
            .accessibilityIdentifier("poolHub.page")
        #else
        TimelineView(.periodic(from: .now, by: 15)) { timeline in pageContent(now: timeline.date) }
            .background(FleetTheme.canvas)
            .foregroundStyle(FleetTheme.ink)
            .navigationTitle("Connected pool stats")
            .navigationBarTitleDisplayMode(.inline)
            .fleetPerformanceScreen("Connected pool stats")
            .fleetPagePresentation(isPresented: $showingAddMiner) {
                AddMinerView(store: fleet).fleetPageSheet()
            }
            .task(
                id: LoadIdentity(
                    entries: Set(ConnectedPoolsStore.configuredPools(fleet: fleet)),
                    enabled: fleet.preferences.externalDataEnabled,
                    demo: fleet.isDemo,
                    phase: scenePhase
                )
            ) {
                guard scenePhase == .active, fleet.preferences.externalDataEnabled else {
                    store.clear()
                    return
                }
                while !Task.isCancelled {
                    await store.refresh(fleet: fleet)
                    #if DEBUG
                    applyOutcomeFixture()
                    #endif
                    do { try await Task.sleep(for: .seconds(60)) } catch { return }
                }
            }
            .onDisappear { store.clear() }
            .accessibilityIdentifier("poolHub.page")
        #endif
    }

    private func pageContent(now: Date) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                heading
                contentBody(now: now)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
        }
    }

    #if DEBUG
    private func applyOutcomeFixture() {
        let arguments = ProcessInfo.processInfo.arguments
        guard fleet.isDemo, arguments.contains("--ui-testing") else { return }
        let unavailable = arguments.contains("--ui-test-connected-pool-results=unavailable")
        guard unavailable || arguments.contains("--ui-test-connected-pool-results=unrecorded") else { return }
        let error = MiningInsightsError.http(statusCode: 503)
        var pools = store.poolStats
        var accounts = store.accountStats
        for (key, result) in store.poolStats where unavailable && key.provider == .ckpool {
            pools[key] = MiningDataResult(value: nil, error: error, fetchedAt: result.fetchedAt,
                                          sourceURL: result.sourceURL, sourceTimestamp: nil)
        }
        for key in store.accountStats.keys where key.provider == .ckpool {
            accounts[key] = unavailable ? .failed(error) : .notFound(fetchedAt: .now)
        }
        store.installPreviewResults(poolStats: pools, accountStats: accounts)
    }
    #endif

    private struct LoadIdentity: Equatable {
        let entries: Set<ConfiguredMiningPool>
        let enabled: Bool
        let demo: Bool
        let phase: ScenePhase
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private var loadIdentity: LoadIdentity {
        .init(entries: Set(ConnectedPoolsStore.configuredPools(fleet: fleet, now: desktopNow)),
              enabled: loadsResults, demo: fleet.isDemo,
              phase: fleet.isDemo ? .active : (window == nil ? .inactive : desktopScenePhase))
    }

    private func refreshWhileActive() async {
        guard loadIdentity.enabled, loadIdentity.phase == .active else { store.clear(); return }
        if fleet.isDemo {
            store.loadDesktopDemo(fleet: fleet)
            return
        }
        while !Task.isCancelled {
            guard externalDataEnabled, loadIdentity.phase == .active else { store.clear(); return }
            await store.refresh(fleet: fleet)
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
        }
    }
    #endif
}
