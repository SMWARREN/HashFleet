#if os(macOS)
import AppKit
import AppKitBackend
import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor @Suite(.serialized)
struct DesktopXMRigReviewTests {
    @Test func originalPauseReviewMakesNoRequestUntilConfirmAndCancelCannotBeReplayed() async throws {
        let fixture = Fixture()
        let harness = fixture.harness()
        let sheet = try stage("pause", in: harness)
        #expect(text("xmrig.review.title", in: sheet) == "Pause mining?")
        #expect(text("xmrig.review.miner", in: sheet) == fixture.device.name)
        #expect(text("xmrig.review.effect", in: sheet) == "XMRig will stop hashing but the process stays running and can be resumed.")
        #expect(await fixture.transport.requests.isEmpty)
        let formerConfirm = try button("xmrig.review.confirm", in: sheet)
        #expect(try button("xmrig.review.cancel", in: sheet).accessibilityPerformPress())
        layout(harness)
        #expect(harness.sheetContent(containing: "xmrig.review.title") == nil)
        _ = formerConfirm.accessibilityPerformPress()
        await Task.yield()
        #expect(await fixture.transport.requests.isEmpty)
        #expect(!harness.window.isVisible)
    }

    @Test(arguments: [false, true])
    func exactlyOneReviewedPauseOrResumeIsFollowedByVerifiedFreshState(wasPaused: Bool) async throws {
        let command = wasPaused ? "resume" : "pause"
        let fixture = Fixture(paused: wasPaused, replies: [
            .summary(paused: wasPaused), .accepted, .summary(paused: !wasPaused)
        ])
        let harness = fixture.harness()
        let sheet = try stage(command, in: harness)
        #expect(text("xmrig.review.title", in: sheet) == (wasPaused ? "Resume mining?" : "Pause mining?"))
        let originalEffect = wasPaused ? "XMRig will resume hashing with its existing local configuration."
            : "XMRig will stop hashing but the process stays running and can be resumed."
        #expect(text("xmrig.review.effect", in: sheet) == originalEffect)
        #expect(await fixture.transport.requests.isEmpty)
        let confirm = try button("xmrig.review.confirm", in: sheet)
        #expect(confirm.accessibilityPerformPress())
        _ = confirm.accessibilityPerformPress()
        let feedback = try await waitFor("xmrig.control.result", in: harness)
        #expect(feedback == "Fixture \(command) verified by a fresh read.")
        try await expectRequests(fixture, paths: ["/2/summary", "/json_rpc", "/2/summary"], rpc: command)
        #expect(text("xmrig.control.status", in: harness.root) == (wasPaused ? "Mining" : "Paused"))
        #expect(fixture.store.snapshot(for: fixture.device.id)?.info?.raw["miningPaused"] == .bool(wasPaused))
    }

    @Test(arguments: ["another-worker", "already-paused", "missing-state"])
    func freshPreflightMustMatchBothReviewedWorkerAndKnownState(change: String) async throws {
        let response: Reply = switch change {
        case "another-worker": .summary(paused: false, worker: "different-worker")
        case "already-paused": .summary(paused: true)
        default: .init(status: 200, json: #"{"worker_id":"fixture-worker","hashrate":{"total":[800]}}"#)
        }
        let fixture = Fixture(replies: [response])
        let harness = fixture.harness()
        let sheet = try stage("pause", in: harness)
        #expect(try button("xmrig.review.confirm", in: sheet).accessibilityPerformPress())
        #expect(try await waitFor("xmrig.control.error", in: harness).contains("Nothing was sent"))
        try await expectRequests(fixture, paths: ["/2/summary"])
    }

    @Test(arguments: [true, false])
    func commandFailureOrMismatchDoesNotRetryOrClaimSuccess(accepted: Bool) async throws {
        let fixture = Fixture(replies: accepted
            ? [.summary(paused: false), .accepted, .summary(paused: false)]
            : [.summary(paused: false), .init(status: 500, json: "SYNTHETIC_RAW_RESPONSE")])
        let harness = fixture.harness()
        let review = try stage("pause", in: harness)
        #expect(try button("xmrig.review.confirm", in: review).accessibilityPerformPress())
        let feedback = try await waitFor("xmrig.control.error", in: harness)
        #expect(feedback.contains("No retry was sent"))
        #expect(!feedback.contains("SYNTHETIC_RAW_RESPONSE"))
        #expect(text("xmrig.control.status", in: harness.root) == "Not verified")
        #expect(text("xmrig.control.result", in: harness.root) == nil)
        _ = try button("xmrig.control.pause", in: harness.root).accessibilityPerformPress()
        layout(harness)
        #expect(harness.sheetContent(containing: "xmrig.review.title") == nil)
        try await expectRequests(fixture, paths: accepted ? ["/2/summary", "/json_rpc", "/2/summary"]
            : ["/2/summary", "/json_rpc"], rpc: "pause")
    }

    @Test func transportMustBeExplicitAndNoFixtureCanTargetAnotherHostOrUseCredentials() async throws {
        let readOnly = Fixture()
        for (fixture, withTransport) in [(readOnly, false), (Fixture(address: "other.invalid"), true),
                                         (Fixture(address: "xmrig-fixture.invalid:80"), true),
                                         (Fixture(credentialRef: "synthetic-reference"), true), (Fixture(paused: nil), true)] {
            let harness = fixture.harness(withTransport: withTransport)
            layout(harness)
            #expect(text("xmrig.control.readOnly", in: harness.root) != nil)
            for command in ["pause", "resume"] {
                _ = try button("xmrig.control.\(command)", in: harness.root).accessibilityPerformPress()
                layout(harness)
                #expect(harness.sheetContent(containing: "xmrig.review.title") == nil)
            }
            #expect(await fixture.transport.requests.isEmpty)
        }
    }

    @Test func staleOrDemoRouteInvalidatesRetainedConfirmBeforeAnyRequest() async throws {
        for demo in [false, true] {
            let fixture = Fixture()
            let harness = fixture.harness()
            let sheet = try stage("pause", in: harness)
            let confirm = try button("xmrig.review.confirm", in: sheet)
            if demo {
                fixture.store.loadDemo()
                fixture.store.devices = [fixture.device]
            } else {
                fixture.store.snapshots[fixture.device.id]?.updatedAt = .now.addingTimeInterval(-3600)
            }
            _ = confirm.accessibilityPerformPress()
            await Task.yield()
            layout(harness)
            #expect(await fixture.transport.requests.isEmpty)
            #expect(harness.sheetContent(containing: "xmrig.review.title") == nil)
            if demo {
                #expect(text("xmrig.control.readOnly", in: harness.root) == "Demo controls are read only.")
                #expect(text("xmrig.control.version", in: harness.root) == nil)
            }
        }
    }

    private func layout(_ harness: DesktopCompatibilityHarness<XMRigControlView>) {
        harness.layout(width: 820, height: 730, textScale: 1.75)
    }

    private func stage(_ action: String, in harness: DesktopCompatibilityHarness<XMRigControlView>) throws -> NSView {
        layout(harness)
        #expect(try button("xmrig.control.\(action)", in: harness.root).accessibilityPerformPress())
        layout(harness)
        return try #require(harness.sheetContent(containing: "xmrig.review.title"), "Original XMRig review did not mount")
    }

    private func waitFor(_ id: String, in harness: DesktopCompatibilityHarness<XMRigControlView>) async throws -> String {
        let deadline = ContinuousClock.now + .seconds(3)
        while text(id, in: harness.root) == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
            layout(harness)
        }
        return try #require(text(id, in: harness.root))
    }

    private func expectRequests(_ fixture: Fixture, paths: [String], rpc: String? = nil) async throws {
        let requests = await fixture.transport.requests
        #expect(requests.map(\.path) == paths)
        #expect(requests.map(\.method) == paths.map { $0 == "/json_rpc" ? "POST" : "GET" })
        if let rpc {
            let request = try #require(requests.first { $0.path == "/json_rpc" })
            #expect(try JSONDecoder().decode(JSONValue.self, from: request.body) == .object([
                "id": .integer(1), "jsonrpc": .string("2.0"), "method": .string(rpc)
            ]))
        }
    }

    private func button(_ id: String, in root: NSView) throws -> NSCustomButton {
        try #require(find(id, in: root) as? NSCustomButton, "Missing native button \(id)")
    }

    private func text(_ id: String, in root: NSView) -> String? { (find(id, in: root) as? NSTextField)?.stringValue }

    private func find(_ id: String, in view: NSView) -> NSView? {
        guard !view.isHidden else { return nil }
        if view.accessibilityIdentifier() == id { return view }
        for child in view.subviews { if let match = find(id, in: child) { return match } }
        return nil
    }

    private struct Reply: Sendable {
        let status: Int
        let json: String

        static func summary(paused: Bool, worker: String = "fixture-worker") -> Self {
            .init(status: 200, json: #"{"worker_id":"\#(worker)","version":"test-fixture","paused":\#(paused),"hashrate":{"total":[800]}}"#)
        }

        static let accepted = Self(status: 200, json: #"{"jsonrpc":"2.0","id":1,"result":{}}"#)
    }

    /// All replies are in memory. No URLSession, credential lookup, DNS or sockets exist here.
    private actor Transport {
        struct Request: Sendable {
            let method: String
            let path: String
            let body: Data
        }
        var requests: [Request] = []
        var replies: [Reply]
        init(_ replies: [Reply]) { self.replies = replies }

        func send(_ request: URLRequest) throws -> (Data, URLResponse) {
            guard let url = request.url, url.scheme == "http", url.host == "xmrig-fixture.invalid", url.port == nil,
                  request.value(forHTTPHeaderField: "Authorization") == nil else {
                Issue.record("XMRig fixture received an unexpected destination or credential")
                throw URLError(.badURL)
            }
            requests.append(.init(method: request.httpMethod ?? "", path: url.path, body: request.httpBody ?? Data()))
            guard !replies.isEmpty else {
                Issue.record("Unexpected XMRig fixture request")
                throw URLError(.badServerResponse)
            }
            let reply = replies.removeFirst()
            let response = try #require(HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil))
            return (Data(reply.json.utf8), response)
        }
    }

    @MainActor private struct Fixture {
        let resources = DesktopDemoResources()
        let device: MinerDevice
        let transport: Transport
        var store: FleetStore { resources.store }

        init(paused: Bool? = false, address: String = "xmrig-fixture.invalid", credentialRef: String? = nil,
             replies: [Reply] = []) {
            device = MinerDevice(name: "Synthetic CPU miner", address: address, kind: .xmrig,
                                 keychainCredentialReference: credentialRef)
            transport = Transport(replies)
            store.clearDemo()
            store.devices = [device]
            var raw: [String: JSONValue] = ["hostname": .string("fixture-worker"), "version": .string("test-fixture"),
                                            "hashRate": .number(0.0000008)]
            if let paused { raw["miningPaused"] = .bool(paused) }
            store.snapshots[device.id] = .init(info: MinerInfo(raw: raw), updatedAt: .now)
        }

        func harness(withTransport: Bool = true) -> DesktopCompatibilityHarness<XMRigControlView> {
            let send: XMRigAPIClient.FixtureTransport = { [transport] in try await transport.send($0) }
            return DesktopCompatibilityHarness(view: XMRigControlView(device: device, store: store,
                                                                       fixtureTransport: withTransport ? send : nil))
        }
    }
}
#endif
