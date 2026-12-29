#if os(macOS) && DEBUG
import AppKit
import AppKitBackend
import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor @Suite(.serialized)
struct DesktopOriginalMinerLabTests {
    @Test func virtualConfigurationStaysInOneExplicitLab() throws {
        let id = UUID().uuidString.lowercased()
        var env = ["HASHFLEET_LAB_ID": id, "HASHFLEET_LAB_PORTS": "54530,54531"]
        let disabled = try #require(DesktopOriginalMinerLab(environment: env))
        env["HASHFLEET_LAB_EDITABLE"] = "1"
        let lab = try #require(DesktopOriginalMinerLab(environment: env))
        let defaults = try #require(UserDefaults(suiteName: lab.suite))
        defer { defaults.removePersistentDomain(forName: lab.suite) }
        let model = VirtualMinerSettings(lab: lab, defaults: defaults)
        let device = MinerDevice(name: "Gamma", address: "127.0.0.1:54530")
        #expect(!VirtualMinerSettings(lab: disabled, defaults: defaults).permits(device))
        #expect(model.permits(MinerDevice(name: "Gamma", address: "http://127.0.0.1:54530")))
        let original = model.current
        var next = original
        next.target = 54
        next.backup = true
        for address in ["127.0.0.1:54531", "192.0.2.1", "localhost:54530"] {
            #expect(!model.apply(next, replacing: original, for: MinerDevice(name: "", address: address)))
        }
        #expect(!model.apply(.init(target: 67), replacing: original, for: device))
        #expect(model.apply(next, replacing: original, for: device))
        #expect(!model.apply(original, replacing: original, for: device))
        let reopened = VirtualMinerSettings(lab: lab, defaults: defaults)
        #expect(reopened.current == next)
        let info = reopened.reading(MinerInfo(raw: [:]), for: device)
        #expect(info["temptarget"] == .integer(54))
        #expect(info["stratumURL"] == .string("backup.invalid"))
    }

    private let launch = "--acceptance-original-miners"

    @Test func labRequiresDebugAndCanonicalExplicitLoopbackScope() throws {
        #expect(DesktopWorkspaceLaunch.resolve([launch], supportsFixture: true) == .originalMinerLab)
        #expect(DesktopWorkspaceLaunch.resolve([launch], supportsFixture: false) == .preview)
        for conflict in ["--workspace", "--demo", "--ui-testing", launch, launch + "=true"] {
            #expect(DesktopWorkspaceLaunch.resolve([launch, conflict], supportsFixture: true) == .preview)
        }
        #expect(DesktopWorkspaceLaunch.resolve([launch + "=true", "--workspace"], supportsFixture: true) == .preview)
        let id = UUID().uuidString.lowercased()
        for invalid in ["", "54530,", "54530,54530", "054530", "54530, 54532", "80", "4028", "65536", "54530,54531,54532,54533,54534,54535,54536"] {
            #expect(DesktopOriginalMinerLab(environment: ["HASHFLEET_LAB_ID": id, "HASHFLEET_LAB_PORTS": invalid]) == nil)
        }
        #expect(DesktopOriginalMinerLab(environment: ["HASHFLEET_LAB_ID": id.uppercased(), "HASHFLEET_LAB_PORTS": "54530"]) == nil)
        #expect(DesktopOriginalMinerLab(environment: ["HASHFLEET_LAB_ID": id, "HASHFLEET_LAB_PORTS": "54530", "ALL_PROXY": "http://proxy.invalid"]) == nil)
        let lab = try #require(DesktopOriginalMinerLab(environment: ["HASHFLEET_LAB_ID": id, "HASHFLEET_LAB_PORTS": "54530,54532"]))
        #expect(lab.permits(MinerDevice(name: "", address: "127.0.0.1:54530")))
        for forbidden in ["localhost:54530", "https://127.0.0.1:54530", "127.0.0.1:54533", "[::1]:54530", "127.0.0.2:54530", "other.invalid:54530", "http://test@127.0.0.1:54530", "127.0.0.1:54530?x=y"] {
            let device = MinerDevice(name: "", address: forbidden)
            #expect(!lab.permits(device))
        }
        #expect(!lab.permits(MinerDevice(name: "", address: "127.0.0.1:54530", kind: .xmrig)))
        #expect(!lab.permits(MinerDevice(name: "", address: "127.0.0.1:54530", keychainCredentialReference: "blocked")))
    }

    @Test func transportUsesExactTypedGETsAndNeverAcceptsBadResponses() async throws {
        let lab = try #require(DesktopOriginalMinerLab(environment: ["HASHFLEET_LAB_ID": UUID().uuidString.lowercased(),
                                                                    "HASHFLEET_LAB_PORTS": "54530,54532"]))
        let axe = MinerDevice(name: "", address: "127.0.0.1:54530")
        let thor = MinerDevice(name: "", address: "127.0.0.1:54532")
        let observed = RequestPaths()
        let sender: @Sendable (URLRequest) async throws -> (Data, URLResponse) = { request in
            let url = try #require(request.url)
            #expect(request.httpMethod == "GET" && request.httpBody == nil && url.query == nil)
            #expect(request.allHTTPHeaderFields == ["Accept": "application/json"] && !request.httpShouldHandleCookies)
            await observed.add(url.path)
            let json: String
            switch (url.port, url.path) {
            case (54530, "/api/system/info"):
                json = #"{"hostname":"fixture-gamma","boardVersion":"601","ASICModel":"BM1370","version":"v2.15.4","hashRate":1000}"#
            case (54532, "/v2/device/info"):
                json = #"{"ok":true,"data":{"device_model":"THOR P2","firmware_version":"1.1.0 20261113","chip_type":"BM1373"}}"#
            case (54532, "/v2/device/status"):
                json = #"{"ok":true,"data":{"uptime_seconds":40}}"#
            case (54532, "/v2/miner/status"):
                json = #"{"ok":true,"data":{"current_hashrate":1000000000000,"power_consumption":15,"temp_board":42}}"#
            default: throw URLError(.unsupportedURL)
            }
            return (Data(json.utf8), try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)))
        }
        let axeInfo = try await lab.read(device: axe, send: sender)
        #expect(axeInfo.raw["version"]?.stringValue == "v2.15.4")
        let thorInfo = try await lab.read(device: thor, send: sender)
        #expect(thorInfo.raw["version"]?.stringValue == "1.1.0 20261113")
        #expect(await observed.paths.sorted() == ["/api/system/info", "/v2/device/info", "/v2/device/status", "/v2/miner/status"])
        await #expect(throws: URLError.self) {
            _ = try await lab.read(device: MinerDevice(name: "", address: "other.invalid:54530")) { _ in
                Issue.record("An out-of-scope request reached the sender")
                throw URLError(.badURL)
            }
        }
        for (status, bytes, redirect) in [(302, 2, false), (200, 65_537, false), (200, 2, true)] {
            await #expect(throws: URLError.self) {
                _ = try await lab.read(device: axe) { request in
                    let url = try #require(redirect ? URL(string: "http://127.0.0.1:54532/elsewhere") : request.url)
                    return (Data(repeating: 32, count: bytes), try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)))
                }
            }
        }
    }

    @Test func scopedInventoryReopensWithCachedModelWithoutChangingEndpointOrName() throws {
        let lab = try #require(DesktopOriginalMinerLab(environment: [
            "HASHFLEET_LAB_ID": UUID().uuidString.lowercased(), "HASHFLEET_LAB_PORTS": "54530,54532",
        ]))
        let defaults = try #require(UserDefaults(suiteName: lab.suite))
        defer { defaults.removePersistentDomain(forName: lab.suite) }
        let initial = try #require(lab.makeRuntime()).store
        try initial.add(name: "", address: "127.0.0.1:54532", detectedFamily: "thorOS")
        let device = try #require(initial.devices.first)
        let reported = MinerInfo(raw: ["deviceModel": .string("THOR P2"), "ASICModel": .string("BM1373"),
            "version": .string("1.1.0 20261113"), "stratumPassword": .string("private-sentinel")])
        #expect(initial.updateAutomaticName(for: device.id, info: reported))
        initial.cacheSuccessfulInfo(reported, for: device.id, at: Date(), force: true)

        let otherDefaults = try #require(UserDefaults(suiteName: lab.suite))
        let saved = try #require(otherDefaults.data(forKey: FleetStore.storageKey))
        #expect(try JSONDecoder().decode([MinerDevice].self, from: saved) == initial.devices)
        let reopenedRuntime = try #require(lab.makeRuntime())
        let reopened = reopenedRuntime.store
        #expect(reopened.devices == initial.devices)
        #expect(reopened.devices.first?.name == "THOR P2")
        let cached = try #require(reopened.snapshot(for: device.id))
        #expect(cached.isCached && cached.completeSnapshotAt == nil)
        #expect(cached.info?.raw["deviceModel"] == .string("THOR P2"))
        #expect(cached.info?.raw["stratumPassword"] == nil)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: reopenedRuntime))
        defer { reopenedRuntime.stop() }
        harness.layout(width: 1100, height: 850, textScale: 1.75)
        let row = "sidebar.destination.miner-\(device.id)"
        #expect(find(in: harness.root) { $0.accessibilityIdentifier() == row } != nil)
    }

    @Test func originalFirmwareThroughMountedWorkspace() async throws {
        guard ProcessInfo.processInfo.environment["HASHFLEET_RUN_ORIGINAL_LAB"] == "1" else { return }
        let lab = try #require(DesktopOriginalMinerLab(environment: ProcessInfo.processInfo.environment))
        // The owned original-firmware runner starts exactly these three read-only gateways.
        #expect(lab.ports == [54530, 54531, 54532])
        let runtime = try #require(lab.makeRuntime())
        defer { runtime.stop() }
        let store = runtime.store
        #expect(!runtime.allowsDeviceConnections && runtime.isOriginalMinerLab && store.devices.isEmpty)
        #expect(!store.preferences.externalDataEnabled && !store.preferences.realtimeMonitoring)
        #expect(!store.preferences.telemetryStorageEnabled)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime), followsContentResize: true)
        func layout() { harness.layout(width: 1100, height: 850, textScale: 1.75) }
        func press(_ id: String, root: NSView) throws {
            let button = try #require(find(in: root) { $0.accessibilityIdentifier() == id } as? NSCustomButton, "Missing \(id)")
            #expect(button.accessibilityPerformPress())
            layout()
        }
        func enter(_ value: String, in sheet: NSView) throws {
            let wrapper = try #require(find(in: sheet) { $0.accessibilityIdentifier() == "addMiner.address" })
            let field = try #require(find(in: wrapper) { ($0 as? NSTextField)?.isEditable == true } as? NSTextField)
            field.stringValue = value
            field.textDidChange(Notification(name: NSText.didChangeNotification, object: field))
            layout()
        }
        layout()
        try press("sidebar.addMiner", root: harness.root)
        let firstSheet = try #require(harness.sheetContent(containing: "addMiner.title"))
        try enter("out-of-scope.invalid:54530", in: firstSheet)
        try press("addMiner.save", root: firstSheet)
        #expect(find(in: firstSheet) { $0.accessibilityIdentifier() == "addMiner.validationError" } != nil)
        #expect(store.devices.isEmpty)
        for (index, endpoint) in lab.ports.enumerated() {
            if index != 0 { try press("sidebar.addMiner", root: harness.root) }
            let sheet = try #require(harness.sheetContent(containing: "addMiner.title"))
            try enter("127.0.0.1:\(endpoint)", in: sheet)
            try press("addMiner.save", root: sheet)
            try await wait { store.devices.count == index + 1 && harness.sheetContent(containing: "addMiner.title") == nil }
            let device = try #require(store.devices.last)
            #expect(device.address == "http://127.0.0.1:\(endpoint)")
            try await wait { store.snapshot(for: device.id)?.completeSnapshotAt != nil }
            let snapshot = try #require(store.snapshot(for: device.id))
            let version = try #require(snapshot.info?.raw["version"]?.stringValue)
            #expect(version == ["v2.15.4", "1.0.6 20260916", "1.1.0 20261113"][index])
            #expect(snapshot.error == nil && !snapshot.isCached)
            layout()
            #expect(find(in: harness.root) { $0.accessibilityIdentifier() == "sidebar.destination.miner-\(device.id)" } != nil)
            print("ORIGINAL_WORKSPACE live port=\(endpoint) firmware=\(version)")
        }
        runtime.stop()
        let reopened = try #require(lab.makeRuntime()).store
        #expect(reopened.devices == store.devices)
        for device in reopened.devices {
            let restored = try #require(reopened.snapshot(for: device.id))
            #expect(restored.isCached && restored.info?.raw["version"] == store.snapshot(for: device.id)?.info?.raw["version"])
        }
        #expect(store.capabilities.reports.isEmpty)
        print("ORIGINAL_WORKSPACE retained inventory and honest cached firmware after reopen")
    }

    private func find(in node: NSView, matching: (NSView) -> Bool) -> NSView? {
        guard !node.isHidden else { return nil }
        if matching(node) { return node }
        for child in node.subviews {
            if let match = find(in: child, matching: matching) { return match }
        }
        return nil
    }

    private func wait(until ready: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(12)
        while !ready() && clock.now < deadline { try await Task.sleep(for: .milliseconds(40)) }
        try #require(ready(), "Mounted original-miner workspace did not reach the required state")
    }
}

private actor RequestPaths {
    private(set) var paths: [String] = []
    func add(_ path: String) { paths.append(path) }
}
#endif
