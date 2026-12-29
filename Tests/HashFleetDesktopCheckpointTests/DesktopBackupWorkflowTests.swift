#if os(macOS)
import AppKit
import AppKitBackend
import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct DesktopBackupWorkflowTests {
    @Test func originalBackupReviewsBeforeSavingAndExportsOnlyInventory() throws {
        let resources = DesktopDemoResources()
        let store = resources.store
        let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratch) }
        let source = scratch.appendingPathComponent("fixture.json")
        let destination = scratch.appendingPathComponent("export.json")
        let stub = MinerDevice(name: "Fixture ASIC", address: "fixture.invalid")
        try FleetBackup.encode(devices: [stub]).write(to: source)
        var selection: URL? = nil
        let harness = DesktopCompatibilityHarness(view: FleetBackupView(store: store, allowsFileAccess: true,
            pickBackup: { selection }, pickBackupDestination: { destination }))
        func layout() { harness.layout(width: 1200, height: 900) }
        func press(_ id: String) throws {
            let button = try #require(find(id, in: harness.root) as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layout()
        }

        layout()
        try press("fleetBackup.import")
        #expect(find("fleetBackup.preview", in: harness.root) == nil)
        #expect(store.isDemo && store.savedDevices.isEmpty)
        #expect(store.defaults.data(forKey: FleetStore.storageKey) == nil)

        selection = source
        try press("fleetBackup.import")
        #expect(find("fleetBackup.preview", in: harness.root) != nil)
        #expect(store.isDemo && store.savedDevices.isEmpty)
        try press("fleetBackup.dismissPreview")
        #expect(find("fleetBackup.confirm", in: harness.root) == nil)
        #expect(store.defaults.data(forKey: FleetStore.storageKey) == nil)

        try press("fleetBackup.import")
        let changed = MinerDevice(name: "Existing while reviewing", address: "existing.invalid")
        store.savedDevices = [changed]
        try press("fleetBackup.confirm")
        #expect(find("fleetBackup.failure", in: harness.root) != nil)
        #expect(store.isDemo && store.savedDevices == [changed])
        #expect(store.defaults.data(forKey: FleetStore.storageKey) == nil)

        try press("fleetBackup.import")
        try press("fleetBackup.confirm")
        #expect(find("fleetBackup.receipt", in: harness.root) != nil)
        #expect(!store.isDemo && store.devices.map(\.name) == [changed.name, stub.name])
        try press("fleetBackup.export")
        let exported = try Data(contentsOf: destination)
        #expect(try FleetBackup.decode(exported).entries.map(\.name) == [changed.name, stub.name])
        let json = try #require(JSONSerialization.jsonObject(with: exported) as? [String: Any])
        let entries = try #require(json["entries"] as? [[String: String]])
        #expect(entries.allSatisfy { Set($0.keys) == ["address", "name"] })
        #expect(!harness.window.isVisible)
    }

    private func find(_ identifier: String, in view: NSView) -> NSView? {
        var pending = [view]
        var visited = Set<ObjectIdentifier>()
        while let next = pending.popLast() {
            guard visited.insert(ObjectIdentifier(next)).inserted, !next.isHidden else { continue }
            if next.accessibilityIdentifier() == identifier { return next }
            pending.append(contentsOf: next.subviews.reversed())
        }
        return nil
    }
}
#endif
