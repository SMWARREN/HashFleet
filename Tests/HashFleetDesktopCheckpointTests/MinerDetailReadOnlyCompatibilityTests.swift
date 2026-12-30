#if os(macOS)
import AppKit
import Testing
@testable import HashFleetDesktopCompatibility

/// Mounts the real read-only miner detail route with the isolated desktop demo store.
/// The fixture transport denies every request and the runtime is never started.
@MainActor
@Suite(.serialized)
struct MinerDetailReadOnlyCompatibilityTests {
    @Test func sharedStatusAndHistoryRenderFromTheSelectedMinerSnapshot() throws {
        let resources = DesktopDemoResources()
        let device = try #require(resources.store.devices.first)
        let detail = MinerDetailView(device: device, store: resources.store, insights: resources.insights)
        let harness = DesktopCompatibilityHarness(view: detail)
        harness.layout(width: 980, height: 820)

        let text = fields(in: harness.root).map(\.stringValue)
        let identifiers = descendants(in: harness.root).compactMap { $0.accessibilityIdentifier() }
        #expect(text.contains(device.name))
        #expect(text.contains("Sample"))
        #expect(text.contains(where: { $0.contains("Simulated hashrate history") }))
        #expect(identifiers.contains("detail.readings"))
        #expect(identifiers.contains("detail.history"))
        #expect(!text.contains("Control miner"))
        #expect(!text.contains("Apply settings"))

        // Exercise the real shared status card's unavailable state without starting monitoring.
        resources.store.isDemo = false
        resources.store.snapshots[device.id] = MinerSnapshot(info: nil, error: "Fixture timeout")
        harness.layout(width: 980, height: 820, view: detail)
        let errorText = fields(in: harness.root).map(\.stringValue)
        #expect(errorText.contains("Unreachable"))
        #expect(errorText.contains("Connection error: Fixture timeout"))
        #expect(!harness.window.isVisible)
    }

    private func descendants(in view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants(in: $0) }
    }

    private func fields(in view: NSView) -> [NSTextField] {
        descendants(in: view).compactMap { $0 as? NSTextField }
    }
}
#endif
