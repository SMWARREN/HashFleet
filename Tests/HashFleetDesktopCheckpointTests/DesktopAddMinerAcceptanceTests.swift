#if os(macOS) && DEBUG
import AppKit
import AppKitBackend
import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor @Suite(.serialized)
struct DesktopAddMinerAcceptanceTests {
    @Test func fixtureSwitchCannotOpenTheProductionWorkspaceInReleaseOrWhenAmbiguous() {
        let flag = "--acceptance-add-miner"
        #expect(DesktopWorkspaceLaunch(arguments: []) == .preview)
        #expect(DesktopWorkspaceLaunch(arguments: ["--workspace"]) == .workspace)
        #expect(DesktopWorkspaceLaunch(arguments: ["--workspace", "--demo"]) == .preview)
        #expect(DesktopWorkspaceLaunch(arguments: [flag, "--dark"]) == .addMinerFixture)
        #expect(DesktopWorkspaceLaunch.resolve([flag], supportsFixture: false) == .preview)
        for conflict in ["--workspace", "--demo", "--pool-icon-demo", "--ui-testing", flag + "=true"] {
            #expect(DesktopWorkspaceLaunch(arguments: [flag, conflict]) == .preview)
        }
        #expect(DesktopWorkspaceLaunch(arguments: [flag + "=true", "--workspace"]) == .preview)
    }

    @Test func manualFixtureOnlyDecodesItsExactTypedReadWithoutAnHTTPTransaction() throws {
        let fixture = DesktopAddMinerFixture.acceptance
        let device = MinerDevice(name: "Bench", address: fixture.address)
        let allowed = try MinerAPIClient(device: device).request(for: .info)
        let reading = try MinerAPIClient.decodeInfoResponse(DesktopAddMinerFixture.response(for: allowed))
        #expect(reading.raw["version"]?.stringValue == "fixture-1.0")
        let origin = try device.validatedURL()
        #expect(fixture.permitsManual(device, url: origin, token: ""))
        #expect(!fixture.permitsManual(device, url: origin, token: "fixture-token"))
        #expect(!fixture.permitsManual(.init(name: "Other", address: fixture.address, kind: .xmrig), url: origin, token: ""))

        let url = try #require(allowed.url)
        for forbidden in ["https://\(fixture.address)/api/system/info", "http://other.invalid/api/system/info",
                          url.absoluteString + "?legacy=true", url.absoluteString + "#fragment",
                          "http://\(fixture.address)/api/system/asic"] {
            var request = allowed
            request.url = try #require(URL(string: forbidden))
            #expect(throws: URLError.self) { try DesktopAddMinerFixture.response(for: request) }
        }
        for header in ["Authorization", "Cookie"] {
            var request = allowed
            request.setValue("fixture-value", forHTTPHeaderField: header)
            #expect(throws: URLError.self) { try DesktopAddMinerFixture.response(for: request) }
        }
        var mutation = allowed
        mutation.httpMethod = "POST"
        #expect(throws: URLError.self) { try DesktopAddMinerFixture.response(for: mutation) }
        var body = allowed
        body.httpBody = Data([0])
        #expect(throws: URLError.self) { try DesktopAddMinerFixture.response(for: body) }
    }

    @Test func originalManualFormInTheAcceptanceWorkspaceUsesOnlyIsolatedInventory() async throws {
        let ui = Workspace()
        let independent = DesktopDemoResources(addMiner: .acceptance)
        #expect(!ui.runtime.allowsDeviceConnections && !ui.store.isDemo)
        #expect(!ui.store.preferences.externalDataEnabled && !ui.store.preferences.telemetryStorageEnabled)
        #expect(!ui.store.preferences.realtimeMonitoring && ui.store.devices.isEmpty)

        let sheet = try ui.open()
        #expect(ui.text("addMiner.fixtureNotice", in: sheet)?.contains("bench-add.invalid:8080") == true)
        #expect(ui.find("addMiner.kind.xmrig", in: sheet) == nil)
        try ui.enter("unrelated.invalid", in: sheet)
        try ui.press("addMiner.save", in: sheet)
        #expect(ui.text("addMiner.validationError", in: sheet) == "Use the synthetic address shown in this fixture.")
        #expect(ui.store.devices.isEmpty)

        let field = try ui.enter("  BENCH-ADD.invalid:8080/  ", in: sheet)
        #expect(field.sendAction(field.action, to: field.target))
        try await ui.wait { ui.sheet == nil && ui.store.devices.count == 1 }
        let miner = try #require(ui.store.devices.first)
        #expect(miner.address == "http://bench-add.invalid:8080")
        #expect(miner.kind == .espMiner && miner.keychainCredentialReference == nil)
        let stored = try #require(ui.store.defaults.data(forKey: FleetStore.storageKey))
        #expect(try JSONDecoder().decode([MinerDevice].self, from: stored) == [miner])
        #expect(independent.store.devices.isEmpty)
        let row = try #require(ui.find("sidebar.destination.miner-\(miner.id)"))
        #expect(row.menu == nil)
        #expect(ui.store.snapshots.isEmpty && ui.store.capabilities.reports.isEmpty)

        let reopened = try ui.open()
        try ui.enter("bench-add.invalid:8080", in: reopened)
        try ui.press("addMiner.save", in: reopened)
        #expect(ui.text("addMiner.validationError", in: reopened) == "This miner is already in your fleet.")
        #expect(ui.store.defaults.data(forKey: FleetStore.storageKey) == stored)
        try ui.press("addMiner.dismiss", in: reopened)
        #expect(!ui.harness.window.isVisible)
    }

    @Test func originalDiscoveryStopsAtOneSyntheticResultThenRescansAndAddsOnlyMissingMiners() async throws {
        let ui = Workspace()
        let sheet = try ui.open()
        let first = "addMiner.discoveryResult.discovery-one.invalid"
        let second = "addMiner.discoveryResult.discovery-two.invalid"
        let progress = "Scanning for miners. Checked 1 of 2 addresses. 1 miner found."
        try ui.press("addMiner.discoveryStart", in: sheet)
        try await ui.wait { ui.find("addMiner.discoveryProgress", in: sheet)?.accessibilityLabel() == progress }
        try ui.press("addMiner.discoveryCancel", in: sheet)
        try await ui.wait { ui.find(first, in: sheet) != nil && ui.find("addMiner.discoveryOutcome", in: sheet) != nil }
        #expect(ui.find(second, in: sheet) == nil && ui.store.devices.isEmpty)
        try ui.press(first, in: sheet)
        #expect(ui.store.devices.map(\.address) == ["http://discovery-one.invalid"])

        try ui.press("addMiner.discoveryStart", in: sheet)
        try await ui.wait { ui.find(second, in: sheet) != nil }
        #expect(ui.find(first, in: sheet)?.accessibilityValue() as? String == "Added")
        try ui.press("addMiner.addAll", in: sheet)
        try await ui.wait { ui.sheet == nil && ui.store.devices.count == 2 }
        #expect(Set(ui.store.devices.map(\.address)) == ["http://discovery-one.invalid", "http://discovery-two.invalid"])
        #expect(ui.store.snapshots.isEmpty)
    }

    @MainActor private final class Workspace {
        let runtime: DesktopFleetRuntime
        let harness: DesktopCompatibilityHarness<DesktopFleetWorkspace>
        var store: FleetStore { runtime.store }
        var sheet: NSView? { harness.sheetContent(containing: "addMiner.title") }

        init() {
            runtime = DesktopFleetRuntime(offline: DesktopDemoResources(addMiner: .acceptance))
            harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime), followsContentResize: true)
        }

        func layout() { harness.layout(width: 1000, height: 810, textScale: 1.75) }

        func open() throws -> NSView {
            layout()
            try press("sidebar.addMiner")
            return try #require(sheet)
        }

        func press(_ id: String, in root: NSView? = nil) throws {
            let button = try #require(find(id, in: root) as? NSCustomButton, "Missing native button \(id)")
            #expect(button.accessibilityPerformPress())
            layout()
        }

        @discardableResult
        func enter(_ value: String, in sheet: NSView) throws -> NSTextField {
            let wrapper = try #require(find("addMiner.address", in: sheet))
            let field = try #require(first(in: wrapper) { ($0 as? NSTextField)?.isEditable == true } as? NSTextField)
            field.stringValue = value
            field.textDidChange(Notification(name: NSText.didChangeNotification, object: field))
            layout()
            return field
        }

        func wait(until ready: () -> Bool) async throws {
            let clock = ContinuousClock()
            let deadline = clock.now + .seconds(8)
            repeat {
                if ready() { return }
                try await Task.sleep(for: .milliseconds(30))
            } while clock.now < deadline
            try #require(ready(), "Expected state was not rendered by the offscreen workspace")
        }

        func text(_ id: String, in root: NSView) -> String? {
            guard let view = find(id, in: root) else { return nil }
            return (first(in: view) { $0 is NSTextField } as? NSTextField)?.stringValue
        }

        func find(_ id: String, in root: NSView? = nil) -> NSView? {
            first(in: root ?? harness.root) { $0.accessibilityIdentifier() == id }
        }

        private func first(in node: NSView, matching: (NSView) -> Bool) -> NSView? {
            guard !node.isHidden else { return nil }
            if matching(node) { return node }
            for child in node.subviews {
                if let view = first(in: child, matching: matching) { return view }
            }
            return nil
        }
    }
}
#endif
