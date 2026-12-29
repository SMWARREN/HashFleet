#if os(macOS)
import AppKit
import AppKitBackend
import Foundation
import HashFleetCore
import os
import SwiftCrossUI
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor @Suite(.serialized)
struct DesktopManualAddMinerTests {
    @Test func returnChecksTheTypedAddressAndSavesExactlyOneNormalizedMiner() async throws {
        let fixture = Fixture()
        let sheet = try fixture.open()
        #expect(ManualAddTransport.requests == [])
        #expect(try !fixture.isEnabled(fixture.button("addMiner.save", in: sheet)))
        let input = try fixture.enter("  MANUAL-ADD.invalid:8080/  ", id: "addMiner.address", in: sheet)
        try fixture.enter("  Bench fixture  ", id: "addMiner.name", in: sheet)
        #expect(try fixture.isEnabled(fixture.button("addMiner.save", in: sheet)))
        fixture.submit(input)
        try await fixture.wait { fixture.sheet == nil && fixture.store.devices.count == 1 }
        #expect(ManualAddTransport.requests == [ManualAddTransport.allowed])
        let miner = try #require(fixture.store.devices.first)
        #expect(miner.kind == .espMiner && miner.name == "Bench fixture")
        #expect(miner.address == "http://manual-add.invalid:8080")
        let stored = try #require(fixture.store.defaults.data(forKey: FleetStore.storageKey))
        #expect(try JSONDecoder().decode([MinerDevice].self, from: stored) == [miner])
        #expect(fixture.find("sidebar.destination.miner-\(miner.id)", in: fixture.harness.root) != nil)
        #expect(!fixture.harness.window.isVisible)
    }

    @Test func invalidAndDuplicateDraftsDoNotProbeAndHTTPFailureNeverLeaksTheBody() async throws {
        let fixture = Fixture(response: .rejected)
        let existing = MinerDevice(name: "Existing fixture", address: "http://already-configured.invalid")
        fixture.store.devices = [existing]
        fixture.store.persist()
        let stored = try #require(fixture.store.defaults.data(forKey: FleetStore.storageKey))
        let sheet = try fixture.open()

        let invalid = try fixture.enter("manual-add.invalid:8080/api/system/info", id: "addMiner.address", in: sheet)
        fixture.submit(invalid)
        fixture.layout()
        #expect(fixture.message(in: sheet)?.contains("Paths, credentials, queries and fragments are not allowed.") == true)
        #expect(ManualAddTransport.requests.isEmpty)

        let duplicate = try fixture.enter("ALREADY-CONFIGURED.invalid/", id: "addMiner.address", in: sheet)
        #expect(fixture.message(in: sheet) == nil)
        fixture.submit(duplicate)
        fixture.layout()
        #expect(fixture.message(in: sheet) == "This miner is already in your fleet.")
        #expect(ManualAddTransport.requests.isEmpty)

        try fixture.enter("manual-add.invalid:8080", id: "addMiner.address", in: sheet)
        #expect(try fixture.button("addMiner.save", in: sheet).accessibilityPerformPress())
        try await fixture.wait { fixture.message(in: sheet)?.contains("HTTP 503") == true }
        #expect(fixture.message(in: sheet) == "The miner returned HTTP 503. Check the address and try again.")
        #expect(!fixture.labels(in: sheet).joined().contains(ManualAddTransport.privateBody))
        #expect(fixture.sheet === sheet)
        #expect(try fixture.isEnabled(fixture.button("addMiner.save", in: sheet)))
        #expect(ManualAddTransport.requests == [ManualAddTransport.allowed])
        #expect(fixture.store.devices == [existing])
        #expect(fixture.store.defaults.data(forKey: FleetStore.storageKey) == stored)
        #expect(try fixture.button("addMiner.dismiss", in: sheet).accessibilityPerformPress())
        fixture.layout()
        #expect(fixture.sheet == nil)
    }

    enum Exit: CaseIterable, Sendable { case cancel, workspaceNavigation }

    @Test(arguments: Exit.allCases)
    func leavingAnUnansweredCheckStopsItAndNeverSavesOrReusesTheDraft(exit: Exit) async throws {
        let fixture = Fixture(response: .suspend)
        let sheet = try fixture.open()
        let input = try fixture.enter("manual-add.invalid:8080", id: "addMiner.address", in: sheet)
        let save = try fixture.button("addMiner.save", in: sheet)
        #expect(save.accessibilityPerformPress())
        try await fixture.wait { ManualAddTransport.requests == [ManualAddTransport.allowed] }
        #expect(try !fixture.isEnabled(fixture.button("addMiner.save", in: sheet)))
        #expect(!input.isEnabled)
        #expect(fixture.labels(in: sheet).contains("Checking miner…"))
        #expect(ManualAddTransport.suspendedStops == 0)
        // Queued Return and press events cannot start another read while checking.
        fixture.submit(input)
        _ = save.accessibilityPerformPress()
        switch exit {
        case .cancel:
            #expect(try fixture.button("addMiner.dismiss", in: sheet).accessibilityPerformPress())
        case .workspaceNavigation:
            #expect(try fixture.button("dashboard.openSettings", in: fixture.harness.root).accessibilityPerformPress())
        }
        // Replayed controls from the closing sheet cannot start a replacement request.
        _ = save.accessibilityPerformPress()
        try await fixture.wait { fixture.sheet == nil && ManualAddTransport.suspendedStops == 1 }
        #expect(ManualAddTransport.requests == [ManualAddTransport.allowed])
        #expect(fixture.store.devices.isEmpty)
        #expect(fixture.store.defaults.data(forKey: FleetStore.storageKey) == nil)
        let next = try fixture.open()
        #expect(next !== sheet)
        #expect(try fixture.field("addMiner.address", in: next).stringValue.isEmpty)
        #expect(try !fixture.isEnabled(fixture.button("addMiner.save", in: next)))
        #expect(try fixture.button("addMiner.dismiss", in: next).accessibilityPerformPress())
        fixture.layout()
    }

    @Test func offlinePreviewRefusesBothManualSubmissionActions() throws {
        let fixture = Fixture(allowsConnections: false)
        let sheet = try fixture.open()
        let input = try fixture.enter("manual-add.invalid:8080", id: "addMiner.address", in: sheet)
        let save = try fixture.button("addMiner.save", in: sheet)
        #expect(try !fixture.isEnabled(save))
        fixture.submit(input)
        _ = save.accessibilityPerformPress()
        fixture.layout()
        #expect(fixture.find("addMiner.offlineNotice", in: sheet) != nil)
        #expect(fixture.sheet === sheet)
        #expect(ManualAddTransport.requests.isEmpty)
        #expect(fixture.store.devices.isEmpty)
        #expect(fixture.store.defaults.data(forKey: FleetStore.storageKey) == nil)
        #expect(try fixture.button("addMiner.dismiss", in: sheet).accessibilityPerformPress())
        fixture.layout()
    }

    private struct Workspace: View {
        let store: FleetStore
        let insights: MiningInsightsStore
        let allowsConnections: Bool
        @State private var selection: FleetSidebarDestination? = .overview
        @State private var performance = DesktopPerformanceSession(monitor: .init())

        var body: some View {
            FleetSplitView(store: store, insights: insights, sidebarSelection: $selection,
                           allowsDeviceConnections: allowsConnections, performance: performance)
        }
    }

    @MainActor private final class Fixture {
        let store: FleetStore
        let harness: DesktopCompatibilityHarness<Workspace>
        private let name = "app.hashfleet.tests.desktop.manual-add.\(UUID())"
        private let session: URLSession

        init(response: ManualAddTransport.Response = .recognized, allowsConnections: Bool = true) {
            ManualAddTransport.reset(response)
            let defaults = UserDefaults(suiteName: name)!
            defaults.set(FleetPreferences.DashboardMode.full.rawValue, forKey: FleetPreferences.Keys.dashboardMode)
            defaults.set(false, forKey: FleetPreferences.Keys.externalData)
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [ManualAddTransport.self]
            let session = URLSession(configuration: config)
            self.session = session
            store = FleetStore(defaults: defaults, session: session)
            store.preferences.telemetryStorageEnabled = false
            store.preferences.realtimeMonitoring = false
            harness = DesktopCompatibilityHarness(view: Workspace(store: store,
                insights: MiningInsightsStore(session: session), allowsConnections: allowsConnections))
        }

        isolated deinit {
            session.invalidateAndCancel()
            store.defaults.removePersistentDomain(forName: name)
        }

        var sheet: NSView? { harness.sheetContent(containing: "addMiner.title") }
        func layout() { harness.layout(width: 1100, height: 820) }

        func open() throws -> NSView {
            layout()
            #expect(try button("sidebar.addMiner", in: harness.root).accessibilityPerformPress())
            layout()
            return try #require(sheet)
        }

        func wait(until ready: () -> Bool) async throws {
            let clock = ContinuousClock()
            let deadline = clock.now + .seconds(8)
            repeat {
                layout()
                if ready() { return }
                try await Task.sleep(for: .milliseconds(30))
            } while clock.now < deadline
            try #require(ready(), "Manual add did not reach the expected native sheet state")
        }

        func button(_ id: String, in root: NSView) throws -> NSCustomButton {
            try #require(find(id, in: root) as? NSCustomButton, "No native button \(id)")
        }

        func isEnabled(_ button: NSCustomButton) throws -> Bool {
            try #require(button.subviews.compactMap { $0 as? NSButton }.first).isEnabled
        }

        func field(_ id: String, in root: NSView) throws -> NSTextField {
            let wrapper = try #require(find(id, in: root), "No native field \(id)")
            return try #require(descendants(wrapper).compactMap { $0 as? NSTextField }.first { $0.isEditable })
        }

        @discardableResult
        func enter(_ value: String, id: String, in root: NSView) throws -> NSTextField {
            let field = try field(id, in: root)
            field.stringValue = value
            field.textDidChange(Notification(name: NSText.didChangeNotification, object: field))
            layout()
            return field
        }

        func submit(_ field: NSTextField) {
            #expect(field.sendAction(field.action, to: field.target))
        }

        func message(in root: NSView) -> String? {
            (find("addMiner.validationError", in: root) as? NSTextField)?.stringValue
        }

        func labels(in root: NSView) -> [String] {
            descendants(root).flatMap { [($0 as? NSTextField)?.stringValue, $0.accessibilityLabel()].compactMap { $0 } }
        }

        func find(_ id: String, in root: NSView) -> NSView? {
            descendants(root).first { $0.accessibilityIdentifier() == id }
        }

        private func descendants(_ root: NSView) -> [NSView] {
            guard !root.isHidden else { return [] }
            return [root] + root.subviews.flatMap(descendants)
        }
    }
}

/// Closed synthetic session. The suspended case deliberately never produces a reply,
/// so stopLoading there is evidence of cancellation, unlike a completed request.
private final class ManualAddTransport: URLProtocol {
    enum Response: Sendable { case recognized, rejected, suspend }
    static let allowed = "GET http://manual-add.invalid:8080/api/system/info"
    static let privateBody = "SYNTHETIC_PRIVATE_ERROR_DETAIL"

    private struct State: Sendable {
        var response: Response
        var requests: [String] = []
        var suspended: Set<ObjectIdentifier> = []
        var suspendedStops = 0
    }
    private static let state = OSAllocatedUnfairLock(initialState: State(response: .recognized))
    static var requests: [String] { state.withLock { $0.requests } }
    static var suspendedStops: Int { state.withLock { $0.suspendedStops } }
    static func reset(_ response: Response) { state.withLock { $0 = State(response: response) } }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let signature = "\(request.httpMethod ?? "") \(request.url?.absoluteString ?? "")"
        let identifier = ObjectIdentifier(self)
        let isAllowed = signature == Self.allowed && request.httpBody == nil && request.httpBodyStream == nil
            && request.value(forHTTPHeaderField: "Authorization") == nil
        let disposition = Self.state.withLock {
            $0.requests.append(signature)
            if isAllowed && $0.response == .suspend { $0.suspended.insert(identifier) }
            return $0.response
        }
        guard let url = request.url, isAllowed else {
            Issue.record("Manual Add Miner attempted a request outside the single read-only fixture")
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        if disposition == .suspend { return }
        let (status, body) = disposition == .recognized
            ? (200, #"{"version":"fixture-v1","hashRate":1000}"#)
            : (503, #"{"message":"\#(Self.privateBody)"}"#)
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {
        let identifier = ObjectIdentifier(self)
        Self.state.withLock {
            if $0.suspended.remove(identifier) != nil { $0.suspendedStops += 1 }
        }
    }
}
#endif
