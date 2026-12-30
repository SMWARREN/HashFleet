#if os(macOS)
import AppKit
import AppKitBackend
import HashFleetCore
import SwiftCrossUI
import Testing
import os
@testable import HashFleetDesktopCompatibility

extension DesktopMinerCompatibilityRouteTests {
    func expectedReads(_ device: MinerDevice) -> [String] {
        ["GET \(device.address)/api/system/asic", "GET \(device.address)/api/system/info"]
    }

    struct Host: View {
        let fixture: Fixture
        let allowCheck: Bool
        @State private var selection: FleetSidebarDestination? = .overview
        @State private var performance = DesktopPerformanceSession.Holder(session: .init(monitor: .init()))

        var body: some View {
            FleetSplitView(store: fixture.store, insights: fixture.insights, sidebarSelection: $selection,
                           allowsCompatibilityChecks: allowCheck, performance: performance.session)
        }
    }

    @MainActor struct Workspace {
        let harness: DesktopCompatibilityHarness<Host>
        init(fixture: Fixture, allowCheck: Bool = true) {
            harness = DesktopCompatibilityHarness(
                view: Host(fixture: fixture, allowCheck: allowCheck), followsContentResize: true
            )
            layout()
        }
        func layout() { harness.layout(width: 1000, height: 810, textScale: 1.75) }
        func open(_ device: MinerDevice) throws {
            try press("sidebar.destination.miner-\(device.id)")
            try press("detail.compatibility")
        }
        func openEndpointCatalog(_ device: MinerDevice) throws {
            try press("sidebar.destination.miner-\(device.id)")
            try press("detail.endpointExplorer")
        }
        func endpointSearch() throws -> NSTextField {
            let field = try #require(find("endpointCatalog.search"))
            return try #require(views(in: field).compactMap { $0 as? NSTextField }.first { $0.isEditable })
        }
        func enterEndpointSearch(_ search: String) throws {
            let field = try endpointSearch()
            field.stringValue = search
            field.textDidChange(Notification(name: NSText.didChangeNotification, object: field))
            layout()
        }
        func press(_ id: String) throws {
            #expect(try button(id).accessibilityPerformPress())
            layout()
        }
        func button(_ id: String) throws -> NSCustomButton {
            try #require(find(id) as? NSCustomButton, "Missing native button \(id)")
        }
        func find(_ id: String, in root: NSView? = nil) -> NSView? {
            firstVisibleView(in: root ?? harness.root) { $0.accessibilityIdentifier() == id }
        }
        func text(_ id: String) -> String? {
            guard let view = find(id) else { return nil }
            return (firstVisibleView(in: view) { $0 is NSTextField } as? NSTextField)?.stringValue
        }
        private func firstVisibleView(in node: NSView, matching predicate: (NSView) -> Bool) -> NSView? {
            // Match the existing visible depth-first order without materializing the tree at every poll.
            guard !node.isHidden else { return nil }
            if predicate(node) { return node }
            for child in node.subviews {
                if let match = firstVisibleView(in: child, matching: predicate) { return match }
            }
            return nil
        }
        var strings: [String] {
            views(in: harness.root).flatMap { node in [(node as? NSTextField)?.stringValue, node.accessibilityLabel()].compactMap { $0 } }
        }
        private func views(in node: NSView) -> [NSView] { node.isHidden ? [] : [node] + node.subviews.flatMap(views) }
        func readDiagnostics(_ endpoint: String, expecting expected: String) -> String {
            let control = find("endpoint.\(endpoint).run")?.accessibilityLabel() ?? "absent"
            let status = text("endpoint.\(endpoint).status.title") ?? "absent"
            return "Expected \(expected): \(CompatibilityEndpointFixture.requests.count) requests, "
                + "\(CompatibilityEndpointFixture.cancelled) URLProtocol stops, control=\(control), title=\(status)"
        }
        func waitUntil(_ description: @autoclosure () -> String = "The expected offscreen state did not appear",
                       _ test: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(3)
            repeat {
                // Observe the mounted controls without competing with the request and the renderer.
                if test() { return }
                try await Task.sleep(for: .milliseconds(15))
            } while ContinuousClock.now < deadline
            try #require(test(), Comment(rawValue: description()))
        }
    }

    @MainActor final class Fixture {
        let first = MinerDevice(name: "First fixture", address: "first-compatibility.invalid")
        let second = MinerDevice(name: "Second fixture", address: "second-compatibility.invalid")
        let store: FleetStore
        let insights: MiningInsightsStore
        private let suite = "app.hashfleet.tests.desktop.compatibility.\(UUID())"
        private let session: URLSession

        init() {
            CompatibilityEndpointFixture.reset()
            let defaults = UserDefaults(suiteName: suite)!
            defaults.set(FleetPreferences.DashboardMode.full.rawValue, forKey: FleetPreferences.Keys.dashboardMode)
            defaults.set(false, forKey: FleetPreferences.Keys.externalData)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [CompatibilityEndpointFixture.self]
            let session = URLSession(configuration: configuration)
            self.session = session
            store = FleetStore(defaults: defaults, session: session, achievementMerger: { _, _ in }, achievementDeletion: { _ in })
            store.preferences.telemetryStorageEnabled = false
            store.preferences.realtimeMonitoring = false
            store.devices = [first, second]
            store.persist()
            insights = MiningInsightsStore(session: session)
        }
        isolated deinit {
            session.invalidateAndCancel()
            store.defaults.removePersistentDomain(forName: suite)
        }
    }
}

/// Every request is intercepted. Only the named fixture and explicit read paths can succeed.
final class CompatibilityEndpointFixture: URLProtocol {
    private struct PreflightReply: Sendable {
        let status: Int
        let headers: [String: String]
        let suspend: Bool
    }

    private struct State: Sendable {
        var requests: [String] = []
        var cancelled = 0
        var info = 200
        var asic = 200
        var suspend = false
        var interval: String?
        var endpointDetails = false
        var includesPoolDetails = false
        var includesDisplayDetails = false
        var malformedInfo = false
        var scoreboardStatus = 200
        var scoreboard = """
            [{"difficulty":50000,"job_id":"RAW_PRIVATE_LOW_JOB","extranonce2":"RAW_PRIVATE_NONCE",
              "ntime":1699999999,"nonce":"a1","version_bits":"b1","coin":"RAW_PRIVATE_COIN"},
             {"difficulty":2000000,"job_id":"RAW_PRIVATE_HIGH_JOB","extranonce2":"RAW_PRIVATE_NONCE",
              "ntime":1700000000,"nonce":"a2","version_bits":"b2","coin":" bch ","poolIndex":1}]
            """
        var themeStatus = 200
        var theme = """
            {"colorScheme":" DARK ", "primaryColor":" #FED ", "token":"RAW_PRIVATE_THEME_TOKEN",
             "accentColors":{"--primary-color":"#111","--primary-color-text":"#1234",
             "--highlight-bg":"#abcdef80","--highlight-text-color":"RAW_PRIVATE_THEME_VALUE"}}
            """
        var preflight = PreflightReply(status: 200, headers: [
            "allow": "GET, RAW_PRIVATE_METHOD, OPTIONS",
            "Access-Control-Allow-Methods": "GET, PATCH, OPTIONS",
            "Access-Control-Allow-Origin": "https://private-origin.invalid:8443",
            "ACCESS-CONTROL-ALLOW-HEADERS": "content-type, authorization, RAW_PRIVATE_HEADER",
            "X-Private-Response": "RAW_PRIVATE_UNRELATED_HEADER"
        ], suspend: false)
    }
    private static let state = OSAllocatedUnfairLock(initialState: State())
    static var requests: [String] { state.withLock { $0.requests } }
    static var cancelled: Int { state.withLock { $0.cancelled } }
    static func reset() { state.withLock { $0 = State() } }
    static func interval(_ value: String?) { state.withLock { $0.interval = value } }
    static func poolDetails() { state.withLock { $0.includesPoolDetails = true } }
    static func displayDetails() { state.withLock { $0.includesDisplayDetails = true } }
    static func endpointDetails(malformedInfo: Bool = false) {
        state.withLock {
            $0.endpointDetails = true
            $0.malformedInfo = malformedInfo
        }
    }
    static func codes(info: Int, asic: Int, suspend: Bool = false) {
        state.withLock {
            $0.info = info
            $0.asic = asic
            $0.suspend = suspend
        }
    }

    static func scoreboard(_ payload: String, status: Int = 200) {
        state.withLock {
            $0.scoreboard = payload
            $0.scoreboardStatus = status
        }
    }

    static func theme(_ payload: String, status: Int = 200) {
        state.withLock {
            $0.theme = payload
            $0.themeStatus = status
        }
    }

    static func preflight(status: Int, headers: [String: String] = [:], suspend: Bool = false) {
        state.withLock { $0.preflight = .init(status: status, headers: headers, suspend: suspend) }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let request = self.request
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let (status, suspend, interval, endpointDetails, malformedInfo, payloadOverride, preflight) = Self.state.withLock { state in
            state.requests.append("\(request.httpMethod ?? "") \(url.host ?? "")\(url.path)")
            let (status, payload): (Int, String?) = switch url.path {
            case "/api/system/info": (state.info, state.includesPoolDetails ? Self.poolInfo : (state.includesDisplayDetails ? Self.displayInfo : nil))
            case "/api/system/asic": (state.asic, nil)
            case "/api/system/scoreboard": (state.scoreboardStatus, state.scoreboard)
            case "/api/theme": (state.themeStatus, state.theme)
            default: (404, nil)
            }
            return (status, state.suspend, state.interval, state.endpointDetails, state.malformedInfo, payload, state.preflight)
        }
        let isPreflight = request.httpMethod == "OPTIONS" && url.path == "/api/system/info"
            && ["first-compatibility.invalid", "second-compatibility.invalid"].contains(url.host)
        let isExistingRead = request.httpMethod == "GET" && url.host == "first-compatibility.invalid"
            && ["/api/system/info", "/api/system/asic", "/api/system/scoreboard", "/api/theme"].contains(url.path)
        guard isPreflight || isExistingRead, url.scheme == "http", url.query == nil,
              request.httpBody == nil, request.httpBodyStream == nil,
              request.value(forHTTPHeaderField: "Authorization") == nil else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        if isPreflight {
            respondToPreflight(preflight, request: request, url: url)
            return
        }
        if suspend { return }
        let payload: String = if status != 200 {
            "RAW_PRIVATE_FAILURE"
        } else if let payloadOverride {
            payloadOverride
        } else if url.path == "/api/system/info" {
            malformedInfo ? #"{"unexpected":"RAW_PRIVATE_SHAPE"}"# :
                #"{"version":"fixture-1.0","hostname":"private-compatibility-host","poolPassword":"RAW_PRIVATE_PASSWORD","token":"RAW_PRIVATE_TOKEN""#
                + (interval.map { ",\"statsFrequency\":\($0)" } ?? "")
                + (endpointDetails ? #", "hashRate":1250, "temp":47, "power":11.5"# : "") + "}"
        } else if endpointDetails {
            #"{"asicModel":"Synthetic chip","asicCount":2,"defaultFrequency":500,"frequencyOptions":[400,500],"unknown":"RAW_PRIVATE_ASIC"}"#
        } else {
            #"{"asicModel":"Synthetic chip","unknown":{"opaque":"RAW_PRIVATE_ASIC"}}"#
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(payload.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    private func respondToPreflight(_ preflight: PreflightReply, request: URLRequest, url: URL) {
        guard url.fragment == nil, url.user == nil, url.password == nil,
              !request.httpShouldHandleCookies,
              ["Cookie", "Content-Type", "Origin", "Access-Control-Request-Method", "Access-Control-Request-Headers"]
                .allSatisfy({ request.value(forHTTPHeaderField: $0) == nil }) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        if preflight.suspend { return }
        let response = HTTPURLResponse(url: url, statusCode: preflight.status, httpVersion: "HTTP/1.1",
            headerFields: preflight.headers)!
        if let location = preflight.headers["Location"], let destination = URL(string: location) {
            var redirect = request
            redirect.url = destination
            client?.urlProtocol(self, wasRedirectedTo: redirect, redirectResponse: response)
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if preflight.status != 204 { client?.urlProtocol(self, didLoad: Data("RAW_PRIVATE_PREFLIGHT_BODY".utf8)) }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() { Self.state.withLock { $0.cancelled += 1 } }

    private static let poolInfo = """
        {"version":"fixture-1.0","hostname":"pool-route-fixture","hashRate":1250,
         "stratumURL":"pool.fixture.invalid","stratumPort":3333,"stratumUser":"RAW_PRIVATE_POOL_WALLET",
         "stratumPassword":"RAW_PRIVATE_POOL_PASSWORD","fallbackStratumURL":"stratum+tcp://RAW_PRIVATE_POOL_USER:RAW_PRIVATE_POOL_PASSWORD@backup.fixture.invalid",
         "fallbackStratumPort":4444,"isUsingFallbackStratum":false}
        """
    private static let displayInfo = """
        {"version":"fixture-1.0","hashRate":1250,"rotation":270,"invertscreen":true,"displayTimeout":-1,
         "token":"RAW_PRIVATE_DISPLAY","hostname":"RAW_PRIVATE_DISPLAY_HOST"}
        """
}
#endif
