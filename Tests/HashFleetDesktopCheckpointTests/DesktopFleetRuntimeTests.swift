import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct DesktopFleetRuntimeTests {
    @Test func savedInventoryChangesAndDemoTransitionsUseOriginalReadOnlyMonitoring() async throws {
        let fixture = try WorkspaceFixture()
        defer { fixture.cleanUp() }
        let store = fixture.store
        let runtime = fixture.runtime
        runtime.start()
        runtime.start() // Mounting twice must not start another monitoring session.
        defer { runtime.stop() }

        try store.add(name: "Bench fixture", address: "http://workspace-read.invalid", detectedFamily: "bitaxe")
        try await expectEventually(details: {
            "Bootstrap: \(store.snapshots.values.map { $0.error ?? String(describing: $0.info?.raw) })"
        }, { store.totalHashrate == 1_250 && !store.isRefreshing })
        let saved = try #require(store.devices.first)
        let bootstrap = store.lastRefresh
        try store.rename(saved, name: "Renamed bench fixture")
        try await Task.sleep(for: .milliseconds(30))
        #expect(store.lastRefresh == bootstrap, "Display-only metadata must not restart polling")
        #expect(store.liveTasks.isEmpty, "With realtime disabled, bootstrap is a single HTTP refresh")

        store.loadDemo()
        try await expectEventually { fixture.insights.isDemo }
        #expect(store.totalHashrate == 3_020)
        let savedFleet = FleetStore(defaults: fixture.defaults, session: fixture.session)
        #expect(savedFleet.devices.map(\.name) == ["Renamed bench fixture"])

        store.clearDemo()
        try await expectEventually { !fixture.insights.isDemo && store.totalHashrate == 1_250 && !store.isRefreshing }
        #expect(store.devices.map(\.id) == [saved.id])

        runtime.stop()
        let stopped = store.lastRefresh
        try store.add(name: "Not checked while unmounted", address: "http://unmounted.invalid")
        try await Task.sleep(for: .milliseconds(30))
        #expect(store.lastRefresh == stopped)
        #expect(store.snapshots.count == 1)
    }

    @Test func retentionIsReconciledOnlyWhenEnabledAndNeverUsesGlobalStorageInTests() async throws {
        let fixture = try WorkspaceFixture()
        defer { fixture.cleanUp() }
        var pruned: [Int] = []
        let runtime = DesktopFleetRuntime(store: fixture.store, insights: fixture.insights,
                                          pruneReadings: { pruned.append($0) })
        runtime.start()
        defer { runtime.stop() }
        fixture.store.preferences.telemetryRetention = .week
        fixture.store.preferences.telemetryStorageEnabled = true
        try await expectEventually { pruned == [7] }
        fixture.store.preferences.telemetryRetention = .quarter
        try await expectEventually { pruned == [7, 90] }
        fixture.store.preferences.telemetryStorageEnabled = false
        fixture.store.preferences.telemetryRetention = .year
        try await Task.sleep(for: .milliseconds(30))
        #expect(pruned == [7, 90])
        runtime.stop()
        fixture.store.preferences.telemetryStorageEnabled = true
        try await Task.sleep(for: .milliseconds(30))
        #expect(pruned == [7, 90])
    }

    @Test func explicitOfflineHostNeverStartsMonitoringAfterExitDemo() async throws {
        let resources = DesktopDemoResources()
        let runtime = DesktopFleetRuntime(offline: resources)
        runtime.start()
        defer { runtime.stop() }
        #expect(!runtime.allowsDeviceConnections)
        try resources.store.add(name: "Cannot connect in offline mode", address: "http://offline.invalid")
        try await expectEventually { !resources.insights.isDemo }
        #expect(resources.store.lastRefresh == nil)
        #expect(!resources.store.isRefreshing && resources.store.liveTasks.isEmpty)
        #expect(resources.store.snapshots.isEmpty)
    }

    private func expectEventually(details: () -> String = { "" }, sourceLocation: SourceLocation = #_sourceLocation,
                                  _ predicate: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(8)
        while !predicate(), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(predicate(), Comment(rawValue: details()), sourceLocation: sourceLocation)
    }

    private struct WorkspaceFixture {
        let suite = "hashfleet.desktop.runtime.\(UUID().uuidString)"
        let defaults: UserDefaults
        let session: URLSession
        let store: FleetStore
        let insights: MiningInsightsStore
        let runtime: DesktopFleetRuntime

        @MainActor init() throws {
            defaults = try #require(UserDefaults(suiteName: suite))
            defaults.set(false, forKey: FleetPreferences.Keys.externalData)
            defaults.set(false, forKey: FleetPreferences.Keys.telemetryStorageEnabled)
            defaults.set(false, forKey: FleetPreferences.Keys.realtimeMonitoring)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [WorkspaceReadOnlyProtocol.self]
            session = URLSession(configuration: configuration)
            store = FleetStore(defaults: defaults, session: session)
            insights = MiningInsightsStore(session: session)
            runtime = DesktopFleetRuntime(store: store, insights: insights)
        }

        func cleanUp() {
            session.invalidateAndCancel()
            defaults.removePersistentDomain(forName: suite)
        }
    }
}

private final class WorkspaceReadOnlyProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard request.httpMethod == "GET", let url = request.url,
              url.host == "workspace-read.invalid", url.path == "/api/system/info",
              let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                             headerFields: ["Content-Type": "application/json"]) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let json = #"{"hashRate":1250,"power":19.2,"temp":55,"hostname":"fixture","uptimeSeconds":10}"#
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
