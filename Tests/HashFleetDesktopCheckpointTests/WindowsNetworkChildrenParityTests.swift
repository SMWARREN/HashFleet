import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
import HashFleetCore
@testable import HashFleetDesktopCompatibility

#if os(macOS)
import AppKit
import AppKitBackend
#endif

@MainActor @Suite(.serialized)
struct WindowsNetworkChildrenParityTests {
    @Test func demoUsesOriginalConnectedPoolSamplesWithoutTransport() async {
        let resources = DesktopDemoResources()
        let session = PoolChildFixture.session()
        defer { session.invalidateAndCancel() }
        let poolStore = ConnectedPoolsStore(session: session)
        let poolHub = PoolStatsHubView(fleet: resources.store, store: poolStore)
        #expect(!resources.store.preferences.externalDataEnabled)
        #expect(!poolHub.externalDataEnabled)
        poolStore.loadDesktopDemo(fleet: resources.store)
        #expect(poolStore.poolStats[.init(provider: .ckpool, coin: .btc)]?.value?.hashRate1hrHPS == 12.5e15)
        #expect(poolStore.accountStats.count > 0)

        let insights = MiningInsightsStore(session: session)
        insights.setDemo(true)
        let lookup = CKPoolLookupView(insights: insights, fleet: resources.store)
        #expect(!lookup.externalDataEnabled)
        await insights.lookup(address: PoolChildFixture.testAddress)
        #expect(insights.userLookup == nil)
        #expect(PoolChildFixture.requests.isEmpty)
    }

    #if os(macOS)
    @Test func workspaceMountsOriginalChildrenAndKeepsOfflineHostOffAfterDemo() async throws {
        let resources = DesktopDemoResources()
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: .init(offline: resources)))
        func layout() { harness.layout(width: 1280, height: 912) }
        func click(_ id: String) throws { try press(id, in: harness.root); layout() }

        layout()
        try click("dashboard.networkDetails")
        #expect(find("insights.title", in: harness.root) != nil)
        try click("insights.poolHub")
        #expect(find("poolHub.title", in: harness.root) != nil)
        #expect(find("poolHub.disabled", in: harness.root) == nil)
        try await waitFor("poolHub.shareHistory", in: harness.root, layout: layout)
        let disclosure = try #require(find("poolHub.shareHistory", in: harness.root))
        #expect(disclosure.accessibilityValue() as? String == "Collapsed")
        #expect(find("poolHub.shareHistoryDetails", in: harness.root) == nil)
        try click("poolHub.shareHistory")
        #expect(find("poolHub.shareHistoryDetails", in: harness.root) != nil)
        #expect(disclosure.accessibilityValue() as? String == "Expanded")
        try click("poolHub.shareHistory")
        #expect(find("poolHub.shareHistoryDetails", in: harness.root) == nil)
        #expect(find("poolHub.link.ckpool", in: harness.root) == nil)
        #expect(find("poolHub.link.soloFury", in: harness.root) == nil)

        try click("workspace.back")
        #expect(find("insights.title", in: harness.root) != nil)
        try click("insights.lookup")
        #expect(find("poolLookup.privacy.title", in: harness.root) != nil)
        let demoInput = try #require(find("poolLookup.address", in: harness.root) as? NSTextField)
        #expect(!demoInput.isEnabled)
        try click("poolLookup.submit")
        #expect(resources.insights.userLookup == nil)
        try click("workspace.back")
        try click("sidebar.destination.overview")
        try click("dashboard.exitDemo")
        #expect(!resources.store.isDemo)
        resources.store.preferences.externalDataEnabled = true
        try click("sidebar.destination.network")
        try click("insights.poolHub")
        #expect(find("poolHub.disabled.title", in: harness.root) != nil)
        #expect(find("poolHub.disabled.openPreferences", in: harness.root) == nil)
        try click("workspace.back")
        try click("insights.lookup")
        #expect(find("poolLookup.externalDataOff", in: harness.root) != nil)
        #expect(find("poolLookup.address", in: harness.root) == nil)
        #expect(find("poolLookup.submit", in: harness.root) == nil)
        #expect(find("poolLookup.externalDataPreferences", in: harness.root) == nil)
        #expect(resources.insights.userLookup == nil)
        #expect(!harness.window.isVisible)
    }

    @Test(arguments: [200, 404, 503])
    func nativeCKPoolSubmitUsesOneValidatedReadAndClearsOnPrivacyChange(status: Int) async throws {
        let resources = DesktopDemoResources()
        resources.store.clearDemo()
        resources.store.preferences.externalDataEnabled = true
        let session = PoolChildFixture.session(status: status)
        defer { session.invalidateAndCancel() }
        let insights = MiningInsightsStore(session: session)
        let harness = DesktopCompatibilityHarness(view: CKPoolLookupView(
            insights: insights, fleet: resources.store, allowsExternalData: true
        ))
        func layout() { harness.layout(width: 1050, height: 800) }
        layout()
        let input = try #require(find("poolLookup.address", in: harness.root) as? NSTextField)
        #expect(input.isEnabled)
        #expect(input.accessibilityLabel() == "CKPool Bitcoin payout address")
        #expect(PoolChildFixture.requests.isEmpty)
        input.stringValue = "  \(PoolChildFixture.testAddress)  "
        input.textDidChange(Notification(name: NSControl.textDidChangeNotification, object: input))
        layout()
        #expect(PoolChildFixture.requests.isEmpty)
        try press("poolLookup.submit", in: harness.root)
        let resultID = status == 200 ? "poolLookup.result" : (status == 404 ? "poolLookup.notFound" : "poolLookup.error")
        try await waitFor(resultID, in: harness.root, layout: layout)
        #expect(PoolChildFixture.requests == ["GET /users/\(PoolChildFixture.testAddress)"])
        if status == 200 {
            guard case .found(let result) = insights.userLookup else {
                Issue.record("Expected the original CKPool statistics payload")
                return
            }
            #expect(result.value?.workers == 2)
            #expect(result.value?.shares == 42)
            #expect(find("poolLookup.panel.Rolling hashrate", in: harness.root) != nil)
        }
        // A second press cannot bypass the original one-minute cooldown.
        try press("poolLookup.submit", in: harness.root)
        await Task.yield()
        #expect(PoolChildFixture.requests.count == 1)
        resources.store.preferences.externalDataEnabled = false
        layout()
        try await waitFor("poolLookup.externalDataOff", in: harness.root, layout: layout)
        #expect(insights.userLookup == nil)
        #expect(find(resultID, in: harness.root) == nil)
        resources.store.preferences.externalDataEnabled = true
        layout()
        let reopened = try #require(find("poolLookup.address", in: harness.root) as? NSTextField)
        #expect(reopened.stringValue.isEmpty)
        #expect(!harness.window.isVisible)
    }

    private func waitFor(_ identifier: String, in root: NSView, layout: () -> Void) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while find(identifier, in: root) == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(25))
            layout()
        }
        _ = try #require(find(identifier, in: root), "Missing native control \(identifier)")
    }

    private func press(_ identifier: String, in root: NSView) throws {
        let button = try #require(find(identifier, in: root) as? NSCustomButton, "Missing native button \(identifier)")
        #expect(button.accessibilityPerformPress())
    }

    private func find(_ identifier: String, in view: NSView) -> NSView? {
        guard !view.isHidden else { return nil }
        if view.accessibilityIdentifier() == identifier { return view }
        for child in view.subviews {
            if let match = find(identifier, in: child) { return match }
        }
        return nil
    }
    #endif
}

private final class PoolChildFixture: URLProtocol {
    // The same public Bitcoin validation vector as the Core fixtures. No request leaves URLProtocol.
    static let testAddress = "1A1zP1eP5QGefi2DMPTfTL5SLmv7DivfNa"
    private static let lock = NSLock()
    nonisolated(unsafe) private static var state = (status: 451, requests: [String]())

    static var requests: [String] { lock.withLock { state.requests } }

    static func session(status: Int = 451) -> URLSession {
        lock.withLock { state = (status, []) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Self.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let status = Self.lock.withLock {
            Self.state.requests.append("\(request.httpMethod ?? "?") \(url.path)")
            return Self.state.status
        }
        #expect(url.scheme == "https" && url.host == "raw.stats.ckpool.org")
        #expect(url.query == nil && request.httpBody == nil && request.value(forHTTPHeaderField: "Authorization") == nil)
        let body = status == 200 ? #"{"workers":2,"hashrate5m":"1.2T","hashrate1hr":"999G","shares":42}"# : "{}"
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
