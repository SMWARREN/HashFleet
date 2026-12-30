#if os(macOS) && DEBUG
import AppKit
import AppKitBackend
import Foundation
import HashFleetCore
import Testing
import os
@testable import HashFleetDesktopCompatibility

@MainActor @Suite(.serialized)
struct DesktopSelectedMinerAcceptanceTests {
    @Test func selectedMinerLaunchIsDebugOnlyAndCannotCombineWithAnotherWorkspace() {
        let flag = "--acceptance-selected-miner"
        #expect(DesktopWorkspaceLaunch(arguments: [flag, "--light"]) == .selectedMinerFixture)
        #expect(DesktopWorkspaceLaunch(arguments: [flag]).windowTitle == "Hash Fleet (Selected miner fixture)")
        #expect(DesktopWorkspaceLaunch(arguments: []) == .preview)
        #expect(DesktopWorkspaceLaunch(arguments: ["--workspace"]) == .workspace)
        #expect(DesktopWorkspaceLaunch(arguments: ["--acceptance-add-miner"]) == .addMinerFixture)
        #expect(DesktopWorkspaceLaunch.resolve([flag], supportsFixture: false) == .preview)
        for conflict in [flag, "--acceptance-add-miner", "--workspace", "--demo", "--pool-icon-demo", "--ui-testing", flag + "=true"] {
            #expect(DesktopWorkspaceLaunch(arguments: [flag, conflict]) == .preview)
        }
        #expect(DesktopWorkspaceLaunch(arguments: [flag + "=true", "--workspace"]) == .preview)
    }

    @Test func responderRejectsEveryChangeOfIdentityOriginOrRequestKind() async throws {
        let reads = ReadLog()
        let fixture = DesktopSelectedMinerFixture(onRead: reads.append)
        let bench = fixture.first
        let client = try #require(fixture.client(for: bench))
        let request = try client.request(for: .info)
        let url = try #require(request.url)
        #expect(url.absoluteString == "http://bench-read.invalid:8080/api/system/info")

        for target in ["https://\(bench.address)\(url.path)", "http://\(fixture.second.address)\(url.path)",
                       "http://bench-read.invalid\(url.path)", "http://user:synthetic@\(bench.address)\(url.path)",
                       url.absoluteString + "?extra=1", url.absoluteString + "#fragment"] {
            var forbidden = request
            forbidden.url = URL(string: target)
            try #require(forbidden.url != nil)
            #expect(throws: URLError.self) { try fixture.response(for: forbidden, device: bench) }
        }
        for header in ["Authorization", "Cookie", "Content-Type", "Accept"] {
            var forbidden = request
            forbidden.setValue("synthetic", forHTTPHeaderField: header)
            #expect(throws: URLError.self) { try fixture.response(for: forbidden, device: bench) }
        }
        var cookiesOn = request
        cookiesOn.httpShouldHandleCookies = true
        #expect(throws: URLError.self) { try fixture.response(for: cookiesOn, device: bench) }
        var streamed = request
        streamed.httpBodyStream = InputStream(data: Data([1]))
        #expect(throws: URLError.self) { try fixture.response(for: streamed, device: bench) }
        var otherDevice = bench
        otherDevice.keychainCredentialReference = "synthetic-credential-reference"
        #expect(fixture.client(for: otherDevice) == nil && fixture.snapshot(for: otherDevice) == nil)
        otherDevice = bench
        otherDevice.id = UUID()
        #expect(fixture.client(for: otherDevice) == nil)
        otherDevice = bench
        otherDevice.kind = .xmrig
        #expect(fixture.client(for: otherDevice) == nil)
        #expect(throws: URLError.self) { try fixture.response(for: request, device: fixture.second) }
        for endpoint in [MinerEndpoint.settings, .restart, .logs] {
            await #expect(throws: URLError.self) { try await client.execute(endpoint) }
        }
        await #expect(throws: URLError.self) { try await client.execute(.info, body: Data([1])) }
        await #expect(throws: URLError.self) { try await client.execute(.info, query: [.init(name: "legacy", value: "1")]) }
        #expect(throws: URLError.self) { try client.webSocketStream() }
        #expect(reads.values.isEmpty)

        let info = try await client.info()
        #expect(info.hostname == "bench-read" && info.raw["version"]?.stringValue == "fixture-1.0")
        let preflight = try await client.executePreflight(query: [])
        #expect(preflight.statusCode == 204 && preflight.body.isEmpty)
        #expect(reads.values == ["GET \(url.absoluteString)", "OPTIONS \(url.absoluteString)"])
    }

    @Test func originalCompatibilityMakesExactlyTwoReadsAndGeneralAndDisplayUseTheSelectedReport() async throws {
        let ui = Workspace()
        let bench = ui.fixture.first
        let spare = ui.fixture.second
        let store = ui.runtime.store
        #expect(!ui.runtime.allowsDeviceConnections && ui.runtime.addMinerFixture == nil && !store.isDemo)
        #expect(!store.preferences.externalDataEnabled && !store.preferences.telemetryStorageEnabled)
        #expect(!store.preferences.realtimeMonitoring && store.devices == ui.fixture.devices)
        #expect(DesktopDemoResources(addMiner: .acceptance).store.devices.isEmpty)
        #expect(store.defaults.data(forKey: FleetStore.storageKey) == Data("[]".utf8))

        try ui.select(bench)
        try ui.press("detail.compatibility")
        #expect(ui.text("compatibility.status") == "Not checked yet" && ui.reads.values.isEmpty)
        try ui.press("compatibility.check")
        try await ui.wait { ui.text("compatibility.status") == "Both reads supported" }
        let benchReads = ["GET http://\(bench.address)/api/system/info", "GET http://\(bench.address)/api/system/asic"]
        #expect(ui.reads.values.sorted() == benchReads.sorted())
        try ui.press("workspace.back")
        try ui.press("detail.previewControls.settings")
        try ui.press("settings.preview.general")
        #expect(ui.text("settings.general.title") == "General")
        #expect(ui.text("settings.general.interval") == "5 seconds")
        #expect(ui.text("settings.general.hostname.masked") == "Hidden")
        #expect(ui.find("settings.general.saveInterval") == nil)
        try ui.press("workspace.back")
        try ui.press("settings.preview.display")
        #expect(ui.text("settings.display.miner") == bench.name)
        #expect(ui.text("settings.display.rotation") == "270°")
        #expect(ui.text("settings.display.inversion") == "Inverted")
        #expect(ui.text("settings.display.timeout") == "Always on")
        #expect(ui.reads.values.sorted() == benchReads.sorted())

        try ui.select(spare)
        try ui.press("detail.compatibility")
        try ui.press("compatibility.check")
        try await ui.wait { ui.text("compatibility.status") == "Both reads supported" }
        try ui.press("workspace.back")
        try ui.press("detail.previewControls.settings")
        try ui.press("settings.preview.display")
        #expect(ui.text("settings.display.miner") == spare.name)
        #expect(ui.text("settings.display.rotation") == "Not reported")
        #expect(ui.text("settings.display.inversion") == "Not reported")
        #expect(ui.text("settings.display.timeout") == "Not reported")
        let spareReads = ["GET http://\(spare.address)/api/system/info", "GET http://\(spare.address)/api/system/asic"]
        #expect(ui.reads.values.sorted() == (benchReads + spareReads).sorted())
        #expect(store.defaults.data(forKey: FleetStore.storageKey) == Data("[]".utf8))
        #expect(store.defaults.data(forKey: FleetStore.snapshotCacheKey) == Data())

        // An unrecognized record cannot reuse the old action or fall back to URLSession.
        try ui.press("workspace.back")
        try ui.press("workspace.back")
        try ui.press("detail.compatibility")
        let obsolete = try ui.button("compatibility.check")
        var moved = spare
        moved.address = "moved-synthetic.invalid"
        store.devices = [bench, moved]
        _ = obsolete.accessibilityPerformPress()
        ui.layout()
        try ui.select(bench)
        try ui.select(moved)
        try ui.press("detail.compatibility")
        #expect(ui.text("compatibility.status") == "Offline workspace")
        try ui.press("compatibility.check")
        await Task.yield()
        #expect(ui.text("compatibility.status") == "Offline workspace")
        #expect(store.capabilities.report(for: moved) == nil && !store.capabilities.checking.contains(moved.id))
        #expect(ui.reads.values.sorted() == (benchReads + spareReads).sorted())
        #expect(!ui.harness.window.isVisible)
    }

    @Test func originalEndpointExplorerShowsTypedRepliesAndNeverRetriesOrFallsBackAfterA404() async throws {
        let ui = Workspace()
        try ui.select(ui.fixture.first)
        try ui.press("detail.endpointExplorer")
        #expect(ui.find("endpointCatalog.row.\(MinerEndpoint.settings.id)") == nil)
        for (endpoint, name, field, value) in [
            (MinerEndpoint.info, "info", "firmware", "fixture-1.0"), (.asic, "asic", "model", "BM1370"),
            (.theme, "theme", "primary.value", "#123456"), (.scoreboard, "scoreboard", "share.1.coin", "BTC")
        ] {
            let count = ui.reads.values.count
            try ui.press("endpointCatalog.row.\(endpoint.id)")
            #expect(ui.text("endpoint.\(name).status.title") == "No response yet")
            #expect(ui.reads.values.count == count)
            try ui.press("endpoint.\(name).run")
            try await ui.wait { ui.text("endpoint.\(name).\(field)") == value }
            #expect(ui.reads.values.count == count + 1)
            #expect(ui.reads.values.last == "GET http://\(ui.fixture.first.address)\(endpoint.path)")
            try ui.press("workspace.back")
        }

        try ui.press("endpointCatalog.row.\(MinerEndpoint.options.id)")
        try ui.press("endpoint.preflight.run")
        try await ui.wait { ui.text("endpoint.preflight.header.methods") == "GET, OPTIONS" }
        #expect(ui.text("endpoint.preflight.status") == "HTTP 204")
        #expect(ui.text("endpoint.preflight.header.headers") == "Content-Type")
        #expect(ui.text("endpoint.preflight.header.origin.masked") == "Hidden")
        #expect(ui.find("endpoint.preflight.header.origin.value") == nil)
        let obsolete = try ui.button("endpoint.preflight.run")

        try ui.select(ui.fixture.second)
        try ui.press("detail.endpointExplorer")
        try ui.press("endpointCatalog.row.\(MinerEndpoint.options.id)")
        #expect(ui.text("endpoint.preflight.status.title") == "No response yet")
        _ = obsolete.accessibilityPerformPress()
        try ui.press("endpoint.preflight.run")
        try await ui.wait { ui.text("endpoint.preflight.status.detail")?.contains("HTTP 404") == true }
        #expect(ui.find("endpoint.preflight.header.methods") == nil)
        #expect(ui.reads.values.count == 6)
        #expect(Array(ui.reads.values.suffix(2)) == [
            "OPTIONS http://\(ui.fixture.first.address)/api/system/info", "OPTIONS http://\(ui.fixture.second.address)/api/system/info"
        ])
        #expect(ui.runtime.store.capabilities.reports.isEmpty)
    }

    @Test func originalDiagnosticsCopiesOnlyCurrentRevealedSyntheticValues() async throws {
        let ui = Workspace()
        let ssid = "diagnostics.system.wifiSSID"
        try ui.select(ui.fixture.first)
        try ui.press("detail.diagnostics")
        try ui.press("diagnostics.category.system")
        #expect(ui.text("diagnostics.source") == "Last available readings")
        #expect(ui.text("\(ssid).masked") == "Hidden" && ui.find("\(ssid).copy") == nil)
        try ui.press("\(ssid).reveal")
        #expect(ui.text("\(ssid).value") == DesktopSelectedMinerFixture.firstSSID)
        try ui.press("\(ssid).copy")
        let firstCopy = try ui.button("\(ssid).copy")

        try ui.select(ui.fixture.second)
        try ui.press("detail.diagnostics")
        try ui.press("diagnostics.category.system")
        _ = firstCopy.accessibilityPerformPress()
        #expect(ui.text("\(ssid).masked") == "Hidden" && ui.find("\(ssid).copy") == nil)
        #expect(ui.clipboard.values == [DesktopSelectedMinerFixture.firstSSID])
        try ui.press("\(ssid).reveal")
        #expect(ui.text("\(ssid).value") == DesktopSelectedMinerFixture.secondSSID)
        try ui.press("\(ssid).copy")
        #expect(ui.clipboard.values == [DesktopSelectedMinerFixture.firstSSID, DesktopSelectedMinerFixture.secondSSID])

        let store = ui.runtime.store
        let id = ui.fixture.second.id
        var raw = try #require(store.snapshots[id]?.info?.raw)
        raw["ssid"] = .string("unlisted synthetic SSID")
        store.snapshots[id]?.info = MinerInfo(raw: raw)
        ui.layout()
        try await ui.wait { ui.text("\(ssid).masked") == "Hidden" }
        try ui.press("\(ssid).reveal")
        try ui.press("\(ssid).copy")
        #expect(ui.clipboard.values.count == 2)
        #expect(ui.text("\(ssid).copyFailure") == "Couldn’t copy. Try again.")
        #expect(ui.reads.values.isEmpty)
    }

    private final class ReadLog: Sendable {
        private let state = OSAllocatedUnfairLock(initialState: [String]())
        var values: [String] { state.withLock { $0 } }
        func append(_ request: URLRequest) {
            state.withLock { $0.append("\(request.httpMethod ?? "?") \(request.url?.absoluteString ?? "?")") }
        }
    }

    @MainActor private final class ClipboardRecorder {
        var values: [String] = []
        func write(_ value: String) -> Bool {
            values.append(value)
            return true
        }
    }

    @MainActor private final class Workspace {
        let reads: ReadLog
        let fixture: DesktopSelectedMinerFixture
        let runtime: DesktopFleetRuntime
        let clipboard: ClipboardRecorder
        let harness: DesktopCompatibilityHarness<DesktopFleetWorkspace>

        init() {
            let reads = ReadLog()
            let clipboard = ClipboardRecorder()
            let fixture = DesktopSelectedMinerFixture(onRead: reads.append)
            let runtime = DesktopFleetRuntime(offline: DesktopDemoResources(selectedMiner: fixture))
            self.reads = reads
            self.clipboard = clipboard
            self.fixture = fixture
            self.runtime = runtime
            harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime, copyDiagnosticValue: clipboard.write),
                                                  followsContentResize: true)
            layout()
        }

        func layout() { harness.layout(width: 1000, height: 810, textScale: 1.75) }
        func select(_ device: MinerDevice) throws { try press("sidebar.destination.miner-\(device.id)") }
        func press(_ id: String) throws {
            #expect(try button(id).accessibilityPerformPress())
            layout()
        }
        func button(_ id: String) throws -> NSCustomButton {
            try #require(find(id) as? NSCustomButton, "Missing native button \(id)")
        }
        func find(_ id: String) -> NSView? { find(in: harness.root) { $0.accessibilityIdentifier() == id } }
        func text(_ id: String) -> String? {
            guard let node = find(id) else { return nil }
            return (find(in: node) { $0 is NSTextField } as? NSTextField)?.stringValue
        }
        func wait(until ready: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(5)
            repeat {
                if ready() { return }
                try await Task.sleep(for: .milliseconds(20))
            } while ContinuousClock.now < deadline
            try #require(ready(), "Expected the original offscreen control to update")
        }
        private func find(in node: NSView, where matches: (NSView) -> Bool) -> NSView? {
            guard !node.isHidden else { return nil }
            if matches(node) { return node }
            for child in node.subviews {
                if let result = find(in: child, where: matches) { return result }
            }
            return nil
        }
    }
}
#endif
