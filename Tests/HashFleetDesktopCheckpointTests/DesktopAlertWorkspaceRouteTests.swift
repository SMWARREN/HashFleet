#if os(macOS)
import AppKit
import AppKitBackend
import HashFleetCore
import SwiftCrossUI
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor @Suite(.serialized)
struct DesktopAlertWorkspaceRouteTests {
    @Test func offlineWorkspaceOpensBothOriginalEditorsWithoutSavingRealOrDemoPreferences() async throws {
        let resources = DesktopDemoResources()
        let store = resources.store
        let miner = MinerDevice(name: "Saved fixture miner", address: "saved-alert.invalid")
        let temperature = try MinerTemperatureAlertPolicy(isEnabled: true, thresholdCelsius: 87.5)
        let power = try MinerPowerAlertPolicy(isEnabled: true, thresholdWatts: 1250)
        store.clearDemo()
        store.devices = [miner]
        try store.temperatureAlerts.setPolicy(temperature, for: miner.id)
        try store.powerAlerts.setPolicy(power, for: miner.id)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: .init(offline: resources)))

        func layout() { harness.layout(width: 1000, height: 810, textScale: 1.75) }
        func press(_ id: String) throws { try self.press(id, in: harness.root); layout() }
        func texts() -> [String] { descendants(harness.root).compactMap { ($0 as? NSTextField)?.stringValue } }

        layout()
        try press("dashboard.openSettings")
        for (prefix, title, threshold) in [("temperatureAlerts", "Temperature alerts", "87.5"),
                                            ("powerAlerts", "Power alerts", "1250.0")] {
            try press("monitoring.\(prefix)")
            #expect(text("\(prefix).fleetHero", in: harness.root) == title)
            let row = try button("\(prefix).miner.\(miner.id)", in: harness.root)
            // The pinned AppKit custom button does not report nested labels via accessibilityLabel().
            let rowLabels = descendants(row).compactMap { ($0 as? NSTextField)?.stringValue }
            #expect(rowLabels.contains(miner.name))
            try press("\(prefix).miner.\(miner.id)")
            #expect(text("\(prefix).minerHero", in: harness.root) == miner.name)
            let field = try input("\(prefix).threshold", in: harness.root)
            #expect(field.stringValue == threshold)
            #expect(!field.isEnabled)
            #expect(texts().contains("Alert preferences are read-only in the offline workspace."))
            #expect(texts().contains { $0.contains("Windows notification delivery is unavailable") })
            try press("\(prefix).cancel")
            #expect(text("\(prefix).fleetHero", in: harness.root) == title)
            try press("workspace.back")
        }

        store.loadDemo()
        // Simulate a future sample ID colliding with a saved ID. No saved threshold may leak.
        let sample = MinerDevice(id: miner.id, name: "Demo fixture miner", address: "demo-alert.invalid")
        store.devices = [sample]
        layout()
        for (prefix, title, sampleThreshold) in [("temperatureAlerts", "Temperature alerts", MinerTemperatureAlertPolicy().thresholdCelsius),
                                                  ("powerAlerts", "Power alerts", MinerPowerAlertPolicy().thresholdWatts)] {
            try press("monitoring.\(prefix)")
            #expect(text("\(prefix).fleetHero", in: harness.root) == title)
            let row = try button("\(prefix).miner.\(sample.id)", in: harness.root)
            let rowLabels = descendants(row).compactMap { ($0 as? NSTextField)?.stringValue }
            #expect(rowLabels.contains(sample.name))
            #expect(!texts().contains(miner.name))
            try press("\(prefix).miner.\(sample.id)")
            #expect(text("\(prefix).minerHero", in: harness.root) == sample.name)
            let field = try input("\(prefix).threshold", in: harness.root)
            #expect(field.stringValue == String(sampleThreshold))
            #expect(!field.isEnabled)
            #expect(texts().contains("Demo/sample alert settings are read-only."))
            _ = try button("\(prefix).save", in: harness.root).accessibilityPerformPress()
            try press("workspace.back")
            try press("workspace.back")
        }
        await Task.yield()
        #expect(store.temperatureAlerts.policy(for: miner.id) == temperature)
        #expect(store.powerAlerts.policy(for: miner.id) == power)
        #expect(!harness.window.isVisible)
    }

    @Test func authorizedLocalSaveCannotBeReplayedAfterIdentityChangeOrIntoTheNextEditor() async throws {
        let resources = DesktopDemoResources()
        let store = resources.store
        store.clearDemo()
        let miner = MinerDevice(name: "Synthetic power miner", address: "power-alert.invalid")
        store.devices = [miner]
        // Mount the real split with an isolated deny-all store, without a running live runtime.
        let harness = DesktopCompatibilityHarness(view: WritablePreferencesHost(resources: resources))
        func layout() { harness.layout(width: 1000, height: 810) }
        func press(_ id: String) throws { try self.press(id, in: harness.root); layout() }
        func enter(_ value: String) throws {
            let field = try input("powerAlerts.threshold", in: harness.root)
            #expect(field.isEnabled)
            field.stringValue = value
            field.textDidChange(Notification(name: NSText.didChangeNotification, object: field))
            layout()
        }
        let row = "powerAlerts.miner.\(miner.id)"
        layout()
        try press("dashboard.openSettings")
        try press("monitoring.powerAlerts")
        try press(row)
        try enter("1250")
        try press("powerAlerts.save")
        let deadline = ContinuousClock.now + .seconds(3)
        while store.powerAlerts.policy(for: miner.id).thresholdWatts != 1250, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
            layout()
        }
        #expect(FleetPowerAlertPreferences(defaults: store.defaults).policy(for: miner.id).thresholdWatts == 1250)

        try enter("1400")
        let detachedSave = try button("powerAlerts.save", in: harness.root)
        let detachedCancel = try button("powerAlerts.cancel", in: harness.root)
        var changed = miner
        changed.address = "changed-power-alert.invalid"
        store.devices = [changed]
        _ = detachedSave.accessibilityPerformPress()
        layout()
        #expect(text("workspace.unavailable.title", in: harness.root) == "Miner unavailable")
        try press("workspace.unavailable.back")
        try press(row)
        _ = detachedCancel.accessibilityPerformPress()
        layout()
        #expect(text("powerAlerts.minerHero", in: harness.root) == changed.name)
        await Task.yield()
        #expect(store.powerAlerts.policy(for: miner.id).thresholdWatts == 1250)
        #expect(!harness.window.isVisible)
    }

    private struct WritablePreferencesHost: View {
        let resources: DesktopDemoResources
        @State private var selection: FleetSidebarDestination? = .overview
        @State private var performance = DesktopPerformanceSession(monitor: .init())

        var body: some View {
            FleetSplitView(store: resources.store, insights: resources.insights,
                sidebarSelection: $selection, allowsLocalChanges: true, performance: performance)
        }
    }

    private func descendants(_ view: NSView) -> [NSView] {
        guard !view.isHidden else { return [] }
        return [view] + view.subviews.flatMap(descendants)
    }

    private func find(_ id: String, in root: NSView) -> NSView? {
        descendants(root).first { $0.accessibilityIdentifier() == id }
    }

    private func text(_ id: String, in root: NSView) -> String? {
        (find(id, in: root) as? NSTextField)?.stringValue
    }

    private func input(_ id: String, in root: NSView) throws -> NSTextField {
        let wrapper = try #require(find(id, in: root), "Missing native field \(id)")
        let field = descendants(wrapper).compactMap { $0 as? NSTextField }.first { $0.isEditable }
        return try #require(field, "Missing editable native field \(id)")
    }

    private func button(_ id: String, in root: NSView) throws -> NSCustomButton {
        try #require(find(id, in: root) as? NSCustomButton, "Missing native button \(id)")
    }

    private func press(_ id: String, in root: NSView) throws {
        #expect(try button(id, in: root).accessibilityPerformPress())
    }
}
#endif
