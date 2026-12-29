import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

#if os(macOS)
import AppKit
import AppKitBackend
#endif

@MainActor @Suite(.serialized)
struct DesktopSelectedMinerPoolsTests {
    @Test func authorizedRefreshReadsOnlySelectedPoolAndStopsForPrivacyOrStaleData() async throws {
        let fixture = Fixture()
        defer { fixture.cleanup() }
        let fleet = fixture.fleet
        let device = fixture.first
        let pool = try #require(ConnectedPoolsStore.configuredPools(fleet: fleet, deviceID: device.id).first)
        let stats = ConnectedPoolsStore(session: fixture.session)
        let card = FleetPoolsCard(fleet: fleet, deviceID: device.id, allowsExternalData: true, store: stats)
        let offline = FleetPoolsCard(fleet: fleet, deviceID: device.id, store: stats)

        #expect(!(await card.refreshDesktopStatistics(in: .active)), "Default preference is off")
        fleet.preferences.externalDataEnabled = true
        #expect(!(await offline.refreshDesktopStatistics(in: .active)), "An offline host cannot grant permission")
        #expect(!(await card.refreshDesktopStatistics(in: .inactive)))
        #expect(SelectedPoolsTransport.requests.isEmpty)

        #expect(await card.refreshDesktopStatistics(in: .active))
        let key = AccountKey(provider: .ckpool, coin: .btc, address: Fixture.firstPayout, host: pool.host)
        guard case .found(let result) = stats.accountStats[key] else {
            Issue.record("Expected selected miner's normalized account result")
            return
        }
        #expect(result.value?.shares == 42)
        #expect(result.value?.workersCount == 2)
        #expect(stats.poolStats[.init(provider: .ckpool, coin: .btc)]?.value?.hashRate1hrHPS == 12e15)
        #expect(stats.accountStats.count == 1)
        let expected = ["GET /pool/pool.status", "GET /users/\(Fixture.firstPayout)"]
        #expect(SelectedPoolsTransport.requests.sorted() == expected.sorted())
        #expect(await card.refreshDesktopStatistics(in: .active))
        #expect(SelectedPoolsTransport.requests.count == 2, "Original refresh cooldown must hold")

        fleet.preferences.externalDataEnabled = false
        #expect(!(await card.refreshDesktopStatistics(in: .active)))
        #expect(stats.poolStats.isEmpty && stats.accountStats.isEmpty)
        fleet.preferences.externalDataEnabled = true
        fixture.record(device, host: Fixture.firstHost, payout: Fixture.firstPayout, at: .now.addingTimeInterval(-301))
        #expect(ConnectedPoolsStore.configuredPools(fleet: fleet, deviceID: device.id).isEmpty)
        #expect(await card.refreshDesktopStatistics(in: .active))
        fixture.record(device, host: Fixture.firstHost, payout: Fixture.firstPayout, cached: true)
        #expect(await card.refreshDesktopStatistics(in: .active))
        fixture.record(device, host: Fixture.firstHost, payout: Fixture.firstPayout, reconnecting: true)
        #expect(await card.refreshDesktopStatistics(in: .active))
        #expect(stats.poolStats.isEmpty && stats.accountStats.isEmpty)
        #expect(SelectedPoolsTransport.requests.count == 2, "Stale, retained, and reconnecting observations cannot authorize requests")
    }

    @Test func desktopBrowserActionAcceptsOnlyNormalizedPoolHost() {
        #expect(FleetPoolsCard.desktopBrowserAddress(for: Fixture.firstHost) == "https://\(Fixture.firstHost)")
        for invalid in ["Not reported", "Unrecognized pool host", "http://fixture.invalid",
                        "user:pass@fixture.invalid", "fixture.invalid:3333", "fixture.invalid/worker"] {
            #expect(FleetPoolsCard.desktopBrowserAddress(for: invalid) == nil)
        }
    }

    #if os(macOS)
    @Test func workspaceScopesNativeDisclosureAndNeverLooksUpDemoOrOfflineAccounts() async throws {
        let resources = DesktopDemoResources()
        let fleet = resources.store
        let first = try #require(fleet.devices.first)
        let second = try #require(fleet.devices.dropFirst().first)
        Fixture.record(first, host: Fixture.firstHost, payout: Fixture.firstPayout, in: fleet)
        Fixture.record(second, host: Fixture.secondHost, payout: Fixture.secondPayout, in: fleet)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: .init(offline: resources)))
        func layout() { harness.layout(width: 1150, height: 870, textScale: 1.75) }
        func click(_ id: String) throws {
            let button = try #require(visible(in: harness.root).first { $0.accessibilityIdentifier() == id } as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layout()
        }
        func views() -> [NSView] { visible(in: harness.root) }
        func text() -> [String] { views().compactMap { ($0 as? NSTextField)?.stringValue } }
        func detachedAccount() -> Bool { text().contains("Demo account sample · not live") }
        func renderedSlot(expected: String, unexpected: String, payout: String, other: String) throws {
            let hostLabel = try #require(views().first { $0.accessibilityIdentifier() == "minerPools.host.0" } as? NSTextField)
            #expect(hostLabel.stringValue == expected, "Offline/sample hosts must remain noninteractive")
            let card = try #require(views().first { $0.accessibilityIdentifier() == "minerPools.card" })
            let visibleCardText = visible(in: card).compactMap { ($0 as? NSTextField)?.stringValue }
            #expect(!visibleCardText.contains(unexpected))
            #expect(visibleCardText.contains(ConfiguredMiningPool.redactAddress(payout)))
            #expect(!visibleCardText.contains(ConfiguredMiningPool.redactAddress(other)))
            #expect(visible(in: card).allSatisfy { !$0.accessibilityIdentifier().contains(payout) })
            #expect(visibleCardText.allSatisfy { !$0.contains(payout) && !$0.contains("fixture-pool-secret") })
        }

        layout()
        try click("sidebar.destination.miner-\(first.id.uuidString)")
        #expect(!views().contains { $0.accessibilityIdentifier() == "minerPools.card" })
        try click("detail.poolsDisclosure")
        try renderedSlot(expected: Fixture.firstHost, unexpected: Fixture.secondHost,
                         payout: Fixture.firstPayout, other: Fixture.secondPayout)
        #expect(!detachedAccount())
        try click("minerPools.stats.0")
        let deadline = ContinuousClock.now + .seconds(3)
        while !detachedAccount(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(25))
            layout()
        }
        #expect(detachedAccount())
        #expect(text().contains("Demo pool sample · not live"))
        try click("sidebar.destination.miner-\(second.id.uuidString)")
        #expect(!views().contains { $0.accessibilityIdentifier() == "minerPools.card" })
        try click("detail.poolsDisclosure")
        try renderedSlot(expected: Fixture.secondHost, unexpected: Fixture.firstHost,
                         payout: Fixture.secondPayout, other: Fixture.firstPayout)
        #expect(!detachedAccount())
        try click("detail.poolsDisclosure")
        #expect(!views().contains { $0.accessibilityIdentifier() == "minerPools.card" })

        try click("sidebar.destination.overview")
        try click("dashboard.exitDemo")
        #expect(!fleet.isDemo)
        fleet.devices = [first, second]
        fleet.preferences.externalDataEnabled = true
        Fixture.record(first, host: Fixture.firstHost, payout: Fixture.firstPayout, in: fleet)
        layout()
        try click("sidebar.destination.miner-\(first.id.uuidString)")
        try click("detail.poolsDisclosure")
        try click("minerPools.stats.0")
        #expect(views().contains { $0.accessibilityIdentifier() == "minerPools.externalDataOff.0" })
        #expect(!detachedAccount())
        #expect(!harness.window.isVisible)
    }

    private func visible(in view: NSView) -> [NSView] {
        guard !view.isHidden else { return [] }
        return [view] + view.subviews.flatMap { visible(in: $0) }
    }
    #endif

    @MainActor private struct Fixture {
        // Public validation vectors already used by Core tests, never real fleet account data.
        static let firstPayout = "1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa"
        static let secondPayout = "bc1qw508d6qejxtdg4y5r3zarvary0c5xw7kv8f3t4"
        static let firstHost = "solo.ckpool.org"
        static let secondHost = "stratum.ckpool.org"
        let fleet: FleetStore
        let session: URLSession
        private let suite = "app.hashfleet.scoped-pool-fixture.\(UUID())"
        let first = MinerDevice(name: "Selected fixture miner", address: "first-miner.invalid")
        let second = MinerDevice(name: "Other fixture miner", address: "second-miner.invalid")

        init() {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [SelectedPoolsTransport.self]
            SelectedPoolsTransport.reset(allowedPayout: Self.firstPayout)
            session = URLSession(configuration: configuration)
            fleet = FleetStore(defaults: UserDefaults(suiteName: suite)!, session: session)
            fleet.preferences.telemetryStorageEnabled = false
            fleet.preferences.externalDataEnabled = false
            fleet.devices = [first, second]
            record(first, host: Self.firstHost, payout: Self.firstPayout)
            record(second, host: Self.secondHost, payout: Self.secondPayout)
        }

        func record(_ device: MinerDevice, host: String, payout: String, at date: Date = .now,
                    cached: Bool = false, reconnecting: Bool = false) {
            Self.record(device, host: host, payout: payout, at: date, cached: cached, reconnecting: reconnecting, in: fleet)
        }

        static func record(_ device: MinerDevice, host: String, payout: String, at date: Date = .now,
                           cached: Bool = false, reconnecting: Bool = false, in store: FleetStore) {
            store.snapshots[device.id] = MinerSnapshot(info: MinerInfo(raw: [
                "stratumURL": .string(host), "stratumUser": .string("\(payout).test-worker"),
                "stratumPassword": .string("fixture-pool-secret"), "isUsingFallbackStratum": .bool(false)
            ]), updatedAt: date, isCached: cached, isReconnecting: reconnecting)
        }

        func cleanup() {
            session.invalidateAndCancel()
            fleet.defaults.removePersistentDomain(forName: suite)
        }
    }
}

private final class SelectedPoolsTransport: URLProtocol {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var state = (payout: "", requests: [String]())

    static var requests: [String] { lock.withLock { state.requests } }
    static func reset(allowedPayout: String) { lock.withLock { state = (allowedPayout, []) } }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return reject() }
        let expectedPayout = Self.lock.withLock {
            Self.state.requests.append("\(request.httpMethod ?? "?") \(url.path)")
            return Self.state.payout
        }
        guard request.httpMethod == "GET", url.scheme == "https", url.host == "raw.stats.ckpool.org",
              url.query == nil, url.user == nil, request.httpBody == nil, request.httpBodyStream == nil,
              request.value(forHTTPHeaderField: "Authorization") == nil,
              request.value(forHTTPHeaderField: "Cookie") == nil else { return reject() }
        let body: String
        switch url.path {
        case "/pool/pool.status":
            body = """
                {"Users":15,"Workers":24}
                {"hashrate1hr":"12P","hashrate1d":"11P"}
                {"bestshare":300}
                """
        case "/users/\(expectedPayout)":
            body = #"{"workers":2,"hashrate1hr":"999G","shares":42}"#
        default: return reject()
        }
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: nil)
        else { return reject() }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    private func reject() { client?.urlProtocol(self, didFailWithError: URLError(.resourceUnavailable)) }
    override func stopLoading() {}
}
