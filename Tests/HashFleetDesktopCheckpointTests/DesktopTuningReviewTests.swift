#if os(macOS)
import AppKit
import AppKitBackend
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor @Suite(.serialized)
struct DesktopTuningReviewTests {
    @Test func originalEditorRequiresReviewAndCancelDoesNotSend() async throws {
        let fixture = Fixture()
        defer { fixture.finish() }
        let harness = fixture.harness()
        layout(harness)
        let apply = try button("tuningSession.apply", in: harness.root)
        try enter("650", in: harness.root)
        layout(harness)
        _ = apply.accessibilityPerformPress()
        layout(harness)
        #expect(harness.sheetContent(containing: "tuningSession.confirmation.title") == nil, "A valid edit without risk acknowledgement cannot open review")
        try acknowledge(in: harness.root)
        try enter("65?", in: harness.root)
        layout(harness)
        #expect(find("tuningSession.master.customError", in: harness.root) != nil)
        _ = apply.accessibilityPerformPress()
        layout(harness)
        #expect(harness.sheetContent(containing: "tuningSession.confirmation.title") == nil, "The last valid staged number cannot hide unfinished input")
        try enter("650", in: harness.root)
        layout(harness)
        #expect(fixture.requests.isEmpty)
        #expect(apply.accessibilityPerformPress())
        layout(harness)
        let sheet = try review(in: harness)
        #expect(text("tuningSession.confirmation.endpoint", in: sheet) == "PATCH /api/system")
        #expect(text("tuningSession.confirmation.address", in: sheet) == fixture.device.address)
        #expect(text("tuningSession.confirmation.summary", in: sheet) == "Frequency: 600 MHz → 650 MHz")
        try expectJSON(in: sheet)
        #expect(fixture.requests.isEmpty)
        let detachedApply = try button("tuningSession.confirmation.apply", in: sheet)
        #expect(try button("tuningSession.confirmation.cancel", in: sheet).accessibilityPerformPress())
        layout(harness)
        #expect(harness.sheetContent(containing: "tuningSession.confirmation.title") == nil)
        _ = detachedApply.accessibilityPerformPress()
        await Task.yield()
        #expect(fixture.requests.isEmpty)
        #expect(text("tuningSession.frequencyValue", in: harness.root) == "Draft: 650 MHz")
        #expect(!harness.window.isVisible)
    }

    @Test(arguments: [true, false])
    func confirmUsesOneFrozenWriteAndSeparatesVerifiedFromRetainedDraft(matches: Bool) async throws {
        let fixture = Fixture(replies: [.json(Fixture.body(600)), .accepted, .json(Fixture.body(matches ? 650 : 640))])
        defer { fixture.finish() }
        let harness = fixture.harness()
        let sheet = try stage(in: harness)
        try expectJSON(in: sheet)
        let confirm = try button("tuningSession.confirmation.apply", in: sheet)
        #expect(confirm.accessibilityPerformPress())
        _ = confirm.accessibilityPerformPress()
        let feedback = try await waitFor(matches ? "tuningSession.status" : "tuningSession.error", in: harness)
        #expect((feedback as? NSTextField)?.stringValue.contains(matches ? "Verified" : "draft is retained") == true)
        #expect(fixture.requests.map(\.method) == ["GET", "PATCH", "GET"])
        #expect(fixture.requests.map(\.path) == ["/api/system/info", "/api/system", "/api/system/info"])
        let patch = try #require(fixture.requests.first { $0.method == "PATCH" })
        #expect(try JSONDecoder().decode(JSONValue.self, from: patch.body) == .object(["frequency": .integer(650)]))
        #expect(text("tuningSession.frequencyValue", in: harness.root) == "Draft: 650 MHz")
        #expect(text("tuningSession.changeSummary", in: harness.root) == (matches
            ? "Choose a value. Nothing is sent while you edit." : "Frequency: 600 MHz → 650 MHz"))
        #expect(fixture.store.snapshot(for: fixture.device.id)?.info?.raw["frequency"] == .number(600))
    }

    @Test func retiringFixtureBeforeScheduledWorkRejectsTheLateRead() async throws {
        let fixture = Fixture(replies: [.json(Fixture.body(600)), .accepted, .json(Fixture.body(650))])
        defer { fixture.finish() }
        let harness = fixture.harness()
        let sheet = try stage(in: harness)
        #expect(try button("tuningSession.confirmation.apply", in: sheet).accessibilityPerformPress())
        #expect(fixture.requests.isEmpty)
        // The AppKit action enqueues a main-actor task. Retire the fixture before yielding to it.
        fixture.finish()
        let feedback = try await waitFor("tuningSession.error", in: harness)
        #expect((feedback as? NSTextField)?.stringValue.isEmpty == false)
        #expect(find("tuningSession.status", in: harness.root) == nil)
        #expect(fixture.store.snapshot(for: fixture.device.id)?.info?.raw["frequency"] == .number(600))
    }

    @Test func changedIdentityAfterReviewIsRejectedBeforeWrite() async throws {
        let fixture = Fixture(replies: [.json(Fixture.body(600, mac: "02:00:00:00:00:02"))])
        defer { fixture.finish() }
        let harness = fixture.harness()
        let sheet = try stage(in: harness)
        #expect(try button("tuningSession.confirmation.apply", in: sheet).accessibilityPerformPress())
        let feedback = try await waitFor("tuningSession.error", in: harness)
        #expect((feedback as? NSTextField)?.stringValue.contains("identity or configured baseline") == true)
        #expect(fixture.requests.map(\.method) == ["GET"])
    }

    @Test func staleSnapshotAfterReviewAndDefaultHostHaveNoActionRoute() async throws {
        let fixture = Fixture()
        defer { fixture.finish() }
        let readOnly = fixture.harness(withSession: false)
        layout(readOnly)
        try acknowledge(in: readOnly.root)
        try enter("650", in: readOnly.root)
        layout(readOnly)
        #expect(find("tuningSession.writeRestriction", in: readOnly.root) != nil)
        _ = try button("tuningSession.apply", in: readOnly.root).accessibilityPerformPress()
        layout(readOnly)
        #expect(readOnly.sheetContent(containing: "tuningSession.confirmation.title") == nil)

        let harness = fixture.harness()
        let sheet = try stage(in: harness)
        fixture.refresh(at: .now.addingTimeInterval(-3_600))
        _ = try button("tuningSession.confirmation.apply", in: sheet).accessibilityPerformPress()
        let feedback = try await waitFor("tuningSession.error", in: harness)
        #expect((feedback as? NSTextField)?.stringValue.contains("no longer available") == true)
        #expect(fixture.requests.isEmpty)
    }

    private func layout(_ harness: DesktopCompatibilityHarness<MinerTuningSessionView>) {
        harness.layout(width: 820, height: 730, textScale: 1.75)
    }

    private func stage(in harness: DesktopCompatibilityHarness<MinerTuningSessionView>) throws -> NSView {
        layout(harness)
        try acknowledge(in: harness.root)
        try enter("650", in: harness.root)
        layout(harness)
        let apply = try button("tuningSession.apply", in: harness.root)
        #expect(apply.accessibilityPerformPress())
        layout(harness)
        return try review(in: harness)
    }

    private func review(in harness: DesktopCompatibilityHarness<MinerTuningSessionView>) throws -> NSView {
        try #require(harness.sheetContent(containing: "tuningSession.confirmation.title"), "Original native tuning review did not mount")
    }

    private func expectJSON(in sheet: NSView) throws {
        let json = try #require(text("tuningSession.confirmation.json", in: sheet))
        #expect(try JSONDecoder().decode(JSONValue.self, from: Data(json.utf8)) == .object(["frequency": .integer(650)]))
    }

    private func acknowledge(in root: NSView) throws {
        let control = try #require(find("tuningSession.riskAcknowledgement", in: root) as? NSSwitch)
        let action = try #require(control.action)
        control.state = .on
        #expect(control.sendAction(action, to: control.target))
    }

    private func enter(_ value: String, in root: NSView) throws {
        let field = try #require(find("tuningSession.master.customInput", in: root) as? NSTextField)
        #expect(field.accessibilityLabel() == "Frequency in MHz")
        #expect(field.isEnabled)
        field.stringValue = value
        field.textDidChange(Notification(name: NSControl.textDidChangeNotification, object: field))
    }

    private func waitFor(_ id: String, in harness: DesktopCompatibilityHarness<MinerTuningSessionView>) async throws -> NSView {
        let deadline = ContinuousClock.now + .seconds(3)
        while find(id, in: harness.root) == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
            layout(harness)
        }
        return try #require(find(id, in: harness.root))
    }

    private func button(_ id: String, in root: NSView) throws -> NSCustomButton {
        try #require(find(id, in: root) as? NSCustomButton, "Missing native button \(id)")
    }

    private func text(_ id: String, in root: NSView) -> String? { (find(id, in: root) as? NSTextField)?.stringValue }

    private func find(_ id: String, in root: NSView) -> NSView? {
        guard !root.isHidden else { return nil }
        if root.accessibilityIdentifier() == id { return root }
        for child in root.subviews { if let match = find(id, in: child) { return match } }
        return nil
    }

    @MainActor private final class Fixture {
        private let resources = DesktopDemoResources()
        private let id = UUID().uuidString
        private let session: URLSession
        let device = MinerDevice(name: "Synthetic review miner", address: "http://tuning-fixture.invalid")
        var store: FleetStore { resources.store }
        var requests: [ConfirmedTuningFixtureProtocol.Captured] { ConfirmedTuningFixtureProtocol.captured(id: id) }

        init(replies: [ConfirmedTuningFixtureProtocol.Reply] = []) {
            session = ConfirmedTuningFixtureProtocol.session(id: id)
            ConfirmedTuningFixtureProtocol.install(replies, id: id)
            store.clearDemo()
            store.devices = [device]
            refresh()
        }

        func refresh(at date: Date = .now) {
            store.snapshots[device.id] = MinerSnapshot(info: MinerInfo(raw: [
                "frequency": .number(600), "coreVoltage": .number(1050), "boardVersion": .string("601a"),
                "ASICModel": .string("BM1370"), "macAddr": .string("02:00:00:00:00:01")
            ]), updatedAt: date)
        }

        static func body(_ frequency: Int, mac: String = "02:00:00:00:00:01") -> String {
            #"{"frequency":\#(frequency),"coreVoltage":1050,"boardVersion":"601a","ASICModel":"BM1370","macAddr":"\#(mac)"}"#
        }

        func harness(withSession: Bool = true) -> DesktopCompatibilityHarness<MinerTuningSessionView> {
            DesktopCompatibilityHarness(view: MinerTuningSessionView(device: device, store: store,
                                                                       fixtureSession: withSession ? session : nil))
        }

        func finish() {
            // The mounted action may still be between its synthetic requests when the test exits.
            // Retire its unique reply queue, not the delegate-free session. Late requests are rejected
            // locally by the protocol while the task releases its last reference to the session.
            ConfirmedTuningFixtureProtocol.remove(id: id)
        }
    }
}
#endif
