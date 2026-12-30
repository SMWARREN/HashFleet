import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility
#if os(macOS)
import AppKit
import AppKitBackend
#endif

@MainActor @Suite(.serialized)
struct DesktopMinerDiagnosticsTests {
    @Test func provenanceUsesCompleteSnapshotTimeAndNeverPromotesRetainedReadings() {
        let now = Date(timeIntervalSince1970: 4000)
        let fresh = MinerSnapshot(updatedAt: now, completeSnapshotAt: now.addingTimeInterval(-10))
        #expect(MinerDiagnosticsView.readingSource(for: fresh, isDemo: false, now: now) == "Read-only miner readings")
        #expect(MinerDiagnosticsView.readingSource(for: fresh, isDemo: true, now: now) == "Simulated readings")
        var stale = fresh
        stale.completeSnapshotAt = now.addingTimeInterval(-121)
        var cached = fresh
        cached.isCached = true
        var reconnecting = fresh
        reconnecting.isReconnecting = true
        var failed = fresh
        failed.error = "Private transport error"
        let partial = MinerSnapshot(updatedAt: now)
        for snapshot in [stale, cached, reconnecting, failed, partial, MinerSnapshot()] {
            #expect(MinerDiagnosticsView.readingSource(for: snapshot, isDemo: false, now: now) == "Last available readings")
        }
    }

    @Test func poolDisplayOnlyOffersSanitizedHostAndKnownProtocolOrReason() {
        let model = MinerDiagnosticsModel(raw: [
            "stratumURL": .string("stratum+tcp://fixture-worker:secret@main.invalid:3333?auth=token#private"),
            "fallbackStratumURL": .string("fallback.invalid:443"),
            "isUsingFallbackStratum": .bool(true),
            "stratumProtocol": .string("SV2"),
            "fallbackStratumProtocol": .string("private-tls-token"),
            "poolConnectionInfo": .string("IPv4 private token"),
            "sharesRejectedReasons": .array([
                .object(["message": .string("Stale share"), "count": .integer(7)]),
                .object(["message": .string("Rejected worker secret"), "count": .integer(0)])
            ])
        ])
        #expect(model.pool.activeConnectionTitle == "Pool · fallback in use")
        #expect(MinerDiagnosticsModel.desktopPoolHost(model.pool.activeConnectionURL) == "fallback.invalid:443")
        #expect(MinerDiagnosticsModel.desktopPoolHost(model.pool.primaryURL ?? "Not reported") == "main.invalid:3333")
        #expect(MinerDiagnosticsModel.desktopPoolHost("stratum+tcp://main.invalid/private-token") == "Unrecognized pool host")
        #expect(MinerDiagnosticsModel.desktopPoolHost("https://main.invalid") == "Unrecognized pool host")
        #expect(MinerDiagnosticsModel.desktopPoolHost("Not reported") == "Not reported")
        #expect(model.pool.primaryProtocol == "SV2")
        #expect(model.pool.fallbackProtocol == "Not recognized")
        #expect(model.pool.poolConnectionInfo == "Not recognized")
        #expect(model.pool.rejectionReasons == [
            .init(message: "Stale share", count: 7), .init(message: "Unrecognized reason (details hidden)", count: 0)
        ])
    }

    @Test func disclosureRequiresTheExactRevealedUTF16AndActiveScene() {
        let composed = "Caf\u{00E9} fixture"
        let decomposed = "Cafe\u{0301} fixture"
        #expect(composed == decomposed) // Swift's usual equality cannot detect this snapshot change.
        var disclosure = FleetSensitiveValueDisclosure()
        disclosure.reveal(composed, isActive: true)
        #expect(disclosure.visibleValue(for: composed, isActive: true)?.utf16.elementsEqual(composed.utf16) == true)
        #expect(disclosure.visibleValue(for: decomposed, isActive: true) == nil)
        #expect(disclosure.visibleValue(for: composed, isActive: false) == nil)
        disclosure.hide()
        #expect(disclosure.visibleValue(for: composed, isActive: true) == nil)
    }

    #if os(macOS)
    @Test func originalWorkspaceShowsAllCategoriesAndRemasksOnIdentityOrModeChange() async throws {
        let resources = DesktopDemoResources()
        let store = resources.store
        let first = MinerDevice(name: "Diagnostic fixture one", address: "miner-one.invalid")
        let second = MinerDevice(name: "Diagnostic fixture two", address: "miner-two.invalid")
        let firstSSID = "synthetic-private-network-one"
        let newSSID = "synthetic-private-network-updated"
        let now = Date()
        store.clearDemo()
        store.devices = [first, second]
        let info = diagnosticInfo(firstSSID: firstSSID)
        store.snapshots[first.id] = MinerSnapshot(info: info, updatedAt: now, completeSnapshotAt: now)
        store.snapshots[second.id] = MinerSnapshot(info: MinerInfo(raw: ["frequency": .number(410)]),
            updatedAt: now, completeSnapshotAt: now.addingTimeInterval(-500), isCached: true)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: .init(offline: resources)))
        func layout() { harness.layout(width: 1024, height: 768, textScale: 1.75) }
        func node(_ id: String) -> NSView? { graph(harness.root).first { $0.accessibilityIdentifier() == id } }
        func text(_ id: String) -> String? { (node(id) as? NSTextField)?.stringValue }
        func texts() -> [String] { graph(harness.root).compactMap { ($0 as? NSTextField)?.stringValue } }
        func press(_ id: String) throws {
            let button = try #require(node(id) as? NSCustomButton, "Missing native action \(id)")
            #expect(button.accessibilityPerformPress())
            layout()
        }
        func select(_ device: MinerDevice) throws { try press("sidebar.destination.miner-\(device.id)") }
        func waitUntil(_ predicate: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(3)
            while !predicate(), ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(20))
                layout()
            }
        }

        layout()
        try select(first)
        #expect(text("detail.identity.activePool") == "main.invalid:3333")
        try press("detail.diagnostics")
        #expect(text("diagnostics.minerName") == first.name)
        #expect(text("diagnostics.source") == "Read-only miner readings")
        #expect(text("diagnostics.section.heading") == "Electrical & clocks")
        #expect(text("diagnostics.freq.configured") == "525 MHz")
        #expect(text("diagnostics.freq.measured") == "518 MHz")
        #expect(text("diagnostics.power") == MinerDiagnosticsModel.formatWatts(0))
        #expect(texts().contains(MinerDiagnosticsModel.ElectricalAndClocks.mainsCurrentDisclaimer))
        try press("diagnostics.category.thermal")
        #expect(text("diagnostics.section.heading") == "Thermal & cooling")
        #expect(text("diagnostics.temp.secondary") == "Not reported / unavailable")
        #expect(text("diagnostics.fan2.rpm") == "0 RPM (or stopped)")
        #expect(node("diagnostics.freq.configured") == nil)
        try press("diagnostics.category.performance")
        #expect(text("diagnostics.hashrate.trend") == MinerDiagnosticsModel.HashrateTrend.rising.title)
        #expect(text("diagnostics.shares.accepted") == "0")
        #expect(text("diagnostics.shares.pending") == "Not reported")
        try press("diagnostics.category.pool")
        #expect(text("diagnostics.pool.active") == "main.invalid:3333")
        #expect(texts().contains("• Stale share"))
        #expect(texts().contains("• Unrecognized reason (details hidden)"))
        #expect(texts().allSatisfy { !$0.contains("private-fixture-credential") && !$0.contains("fixture-worker") })
        try press("diagnostics.category.system")
        #expect(text("diagnostics.system.firmware") == "synthetic-firmware-a")
        #expect(text("diagnostics.system.wifiSSID.masked") == "Hidden")
        #expect(!texts().contains(firstSSID))
        try press("diagnostics.system.wifiSSID.reveal")
        #expect(text("diagnostics.system.wifiSSID.value") == firstSSID)
        var updatedInfo = info.raw
        updatedInfo["ssid"] = .string(newSSID)
        store.snapshots[first.id]?.info = MinerInfo(raw: updatedInfo)
        try await waitUntil { text("diagnostics.system.wifiSSID.masked") == "Hidden" }
        #expect(!texts().contains(firstSSID) && !texts().contains(newSSID))
        try press("diagnostics.system.wifiSSID.reveal")
        #expect(text("diagnostics.system.wifiSSID.value") == newSSID)
        try press("workspace.back")
        #expect(node("diagnostics.minerName") == nil)
        try select(second)
        try press("detail.diagnostics")
        #expect(text("diagnostics.minerName") == second.name)
        #expect(text("diagnostics.source") == "Last available readings")
        #expect(text("diagnostics.freq.configured") == "410 MHz")
        #expect(!texts().contains(newSSID))

        store.loadDemo()
        // Even a colliding device in the new mode must not inherit a retained Diagnostics route.
        store.devices = [second]
        store.snapshots[second.id] = MinerSnapshot(info: MinerInfo(raw: ["frequency": .number(325)]), updatedAt: now)
        try await waitUntil { text("workspace.unavailable.title") == "Readings unavailable" }
        #expect(node("diagnostics.minerName") == nil)
        try press("workspace.unavailable.back")
        try press("detail.diagnostics")
        #expect(text("diagnostics.source") == "Simulated readings")
        #expect(text("diagnostics.freq.configured") == "325 MHz")
        store.snapshots[second.id] = nil
        try await waitUntil { text("workspace.unavailable.title") == "Readings unavailable" }
        #expect(node("diagnostics.freq.configured") == nil)
        try press("workspace.unavailable.back")
        #expect(node("detail.diagnostics") == nil)
        #expect(!harness.window.isVisible)
    }

    private func diagnosticInfo(firstSSID: String) -> MinerInfo {
        MinerInfo(raw: [
            "frequency": .number(525), "actualFrequency": .number(518), "power": .number(0),
            "temp": .number(52), "temp2": .number(-1), "fan2rpm": .number(0),
            "hashRate": .number(420), "hashRate_1m": .number(440), "hashRate_1h": .number(400),
            "sharesAccepted": .integer(0), "sharesRejected": .integer(0),
            "stratumURL": .string("fixture-worker:private-fixture-credential@main.invalid:3333"),
            "sharesRejectedReasons": .array([.string("Stale share"), .string("private-fixture-credential")]),
            "stratumProtocol": .string("private-fixture-credential"),
            "version": .string("synthetic-firmware-a"), "ssid": .string(firstSSID)
        ])
    }

    @Test func originalDiagnosticsCopiesOnlyItsRevealedCurrentValueAndReportsWriterFailure() async throws {
        let resources = DesktopDemoResources()
        let store = resources.store
        let device = MinerDevice(name: "Copy fixture", address: "copy-miner.invalid")
        let ssid = "Caf\u{00E9} test network"
        let replacement = "Cafe\u{0301} test network"
        let identifier = "diagnostics.system.wifiSSID"
        let recorder = ClipboardRecorder()
        let now = Date()
        store.clearDemo()
        store.devices = [device]
        func setSSID(_ value: String, at timestamp: Date) {
            store.snapshots[device.id] = MinerSnapshot(info: MinerInfo(raw: ["ssid": .string(value)]),
                updatedAt: timestamp, completeSnapshotAt: timestamp)
        }
        setSSID(ssid, at: now)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: .init(offline: resources),
            copyDiagnosticValue: { recorder.write($0) }))
        func layout() { harness.layout(width: 1024, height: 768, textScale: 1.75) }
        func node(_ id: String) -> NSView? { graph(harness.root).first { $0.accessibilityIdentifier() == id } }
        func text(_ id: String) -> String? { (node(id) as? NSTextField)?.stringValue }
        func press(_ id: String) throws {
            let button = try #require(node(id) as? NSCustomButton, "Missing native action \(id)")
            #expect(button.accessibilityPerformPress())
            layout()
        }
        func openSystem() throws {
            try press("detail.diagnostics")
            try press("diagnostics.category.system")
        }

        layout()
        try press("sidebar.destination.miner-\(device.id)")
        try openSystem()
        #expect(text("\(identifier).masked") == "Hidden")
        #expect(node("\(identifier).copy") == nil)
        #expect(recorder.values.isEmpty)
        try press("\(identifier).reveal")
        #expect(text("\(identifier).value") == ssid)
        try press("\(identifier).copy")
        #expect(recorder.values == [Array(ssid.utf16)])
        #expect(text("\(identifier).copyFailure") == "Couldn’t copy. Try again.")
        #expect(node("\(identifier).copy")?.accessibilityLabel() == "Copy Wi-Fi SSID")
        recorder.succeeds = true
        try press("\(identifier).copy")
        #expect(recorder.values == [Array(ssid.utf16), Array(ssid.utf16)])
        #expect(node("\(identifier).copyFailure") == nil)
        #expect(node("\(identifier).copy")?.accessibilityLabel() == "Wi-Fi SSID copied")

        let hiddenAction = try #require(node("\(identifier).copy") as? NSCustomButton)
        try press("\(identifier).hide")
        _ = hiddenAction.accessibilityPerformPress()
        #expect(node("\(identifier).copy") == nil)
        #expect(text("\(identifier).masked") == "Hidden")
        #expect(recorder.values.count == 2)

        try press("\(identifier).reveal")
        let outdatedAction = try #require(node("\(identifier).copy") as? NSCustomButton)
        setSSID(replacement, at: now.addingTimeInterval(1))
        _ = outdatedAction.accessibilityPerformPress() // Invoke before the next layout.
        #expect(recorder.values.count == 2)
        let deadline = ContinuousClock.now + .seconds(3)
        while text("\(identifier).masked") != "Hidden", ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
            layout()
        }
        try #require(text("\(identifier).masked") == "Hidden")
        try press("\(identifier).reveal")
        try press("\(identifier).copy")
        #expect(recorder.values.last == Array(replacement.utf16))
        #expect(recorder.values.count == 3)

        let oldCategoryAction = try #require(node("\(identifier).copy") as? NSCustomButton)
        try press("diagnostics.category.thermal")
        _ = oldCategoryAction.accessibilityPerformPress()
        try press("diagnostics.category.system")
        #expect(text("\(identifier).masked") == "Hidden")
        try press("\(identifier).reveal")
        let oldRouteAction = try #require(node("\(identifier).copy") as? NSCustomButton)
        try press("workspace.back")
        try openSystem()
        _ = oldRouteAction.accessibilityPerformPress()
        #expect(node("\(identifier).copy") == nil)
        #expect(recorder.values.count == 3)

        try press("\(identifier).reveal")
        let oldModeAction = try #require(node("\(identifier).copy") as? NSCustomButton)
        store.loadDemo()
        store.devices = [device]
        setSSID(replacement, at: now.addingTimeInterval(1))
        _ = oldModeAction.accessibilityPerformPress()
        layout()
        try press("workspace.unavailable.back")
        try openSystem()
        #expect(text("diagnostics.source") == "Simulated readings")
        try press("\(identifier).reveal")
        #expect(node("\(identifier).copy") == nil)
        #expect(recorder.values.count == 3)
        #expect(!harness.window.isVisible)
    }

    private final class ClipboardRecorder {
        var values: [[UInt16]] = []
        var succeeds = false

        func write(_ value: String) -> Bool {
            values.append(Array(value.utf16))
            return succeeds
        }
    }

    private func graph(_ root: NSView) -> [NSView] {
        guard !root.isHidden else { return [] }
        return [root] + root.subviews.flatMap(graph)
    }
    #endif
}
