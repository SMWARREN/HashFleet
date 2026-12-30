#if os(macOS)
import AppKit
import HashFleetCore
import SwiftCrossUI
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct FleetSidebarSectionsRenderingTests {
    private let analytics = ["Analytics & Insights", "Network insights", "Energy & Efficiency", "Achievements", "Reports & Export"]
    private let management = ["Management", "Backup & Restore", "App settings", "About Hash Fleet", "Support Hash Fleet"]

    @Test func fullViewUsesTheRealDemoOrderAndKeepsTheSameTreeOnResize() {
        let devices = DemoFleet.devices
        let view = sections(visibleCount: devices.count, results: devices)
        let harness = DesktopCompatibilityHarness(view: view)
        harness.layout(width: 300, height: nil)
        let landmarkLabels = fields(in: harness.root).filter {
            let identifier = $0.accessibilityIdentifier() ?? ""
            return !identifier.hasPrefix("sidebar.miner.") || identifier.hasSuffix(".name")
        }
        #expect(landmarkLabels.map(\.stringValue) == ["Fleet", "Overview", "Miners (3)"] + devices.map(\.name) + analytics + management)
        let positions = landmarkLabels.map { label in label.convert(label.bounds, to: harness.root).midY }
        #expect(positions == positions.sorted(by: harness.root.isFlipped ? (<) : (>)))
        #expect(Set(positions).count == positions.count)

        harness.layout(width: 384, height: nil, textScale: 2)
        let resizedFields = fields(in: harness.root)
        #expect(landmarkLabels.allSatisfy { resizedFields.contains($0) })
        #expect(!harness.window.isVisible)
    }

    @Test func essentialsExpansionRevealsToolsWithoutDuplicatingSettings() {
        let first = sections(visibleCount: 0, results: [], essentials: true, menu: true)
        let harness = DesktopCompatibilityHarness(view: first)
        harness.layout(width: 300, height: nil)
        let collapsed = ["Overview", "Miners (0)", "Add your first miner", "Tools", "App settings", "More tools"]
        #expect(fields(in: harness.root).map(\.stringValue) == collapsed)

        let open = sections(visibleCount: 0, results: [], essentials: true, expanded: true, menu: true)
        harness.layout(width: 300, height: nil, view: open)
        #expect(fields(in: harness.root).map(\.stringValue) == collapsed + analytics + management.filter { $0 != "App settings" })

        harness.layout(width: 300, height: nil, view: first)
        #expect(fields(in: harness.root).map(\.stringValue) == collapsed)
    }

    @Test func searchDistinguishesNoMatchesFromTheEmptyFleet() throws {
        let devices = DemoFleet.devices
        let miner = try #require(devices.last)
        let noResults = sections(visibleCount: devices.count, results: [], essentials: true, menu: true)
        let harness = DesktopCompatibilityHarness(view: noResults)
        harness.layout(width: 300, height: nil)
        let footer = ["Tools", "App settings", "More tools"]
        #expect(fields(in: harness.root).map(\.stringValue) == ["Overview", "Miners (3)", "Find a miner", "No matching miners"] + footer)

        let match = FleetSidebarNavigation.filteredDevices(devices, matching: miner.address)
        harness.layout(width: 300, height: nil, view: sections(visibleCount: devices.count, results: match, essentials: true, menu: true))
        let strings = fields(in: harness.root).map(\.stringValue)
        #expect(Array(strings.prefix(5)) == ["Overview", "Miners (3)", "Find a miner", miner.name, miner.address])
        #expect(Array(strings.suffix(3)) == footer)
        #expect(!strings.contains("No matching miners"))

        harness.layout(width: 300, height: nil, view: sections(visibleCount: 1, results: [miner], essentials: true, menu: true))
        #expect(!fields(in: harness.root).map(\.stringValue).contains("Find a miner"))
    }

    private func sections(
        visibleCount: Int, results: [MinerDevice], essentials: Bool = false, expanded: Bool = false, menu: Bool = false
    ) -> some View {
        let readings = DemoFleet.snapshots(for: DemoFleet.devices)
        return VStack(alignment: .leading, spacing: 10) {
            FleetSidebarSections(
                visibleMinerCount: visibleCount, results: results,
                isEssentials: essentials, showsMoreTools: expanded, showsAsMenu: menu
            ) { title in
                Text(title)
            } overview: {
                FleetSidebarTileLabel(title: "Overview", destination: .overview)
            } minerHeading: { title in
                Text(title)
            } search: {
                Text("Find a miner")
            } minerRow: { device in
                MinerSidebarRow(device: device, snapshot: readings[device.id], isDemo: true, isLive: false, wrapsName: menu)
            } empty: {
                Text("Add your first miner")
            } noMatches: {
                Text("No matching miners")
            } fixedRow: { destination in
                if let title = destination.fixedTitle {
                    FleetSidebarTileLabel(title: title, destination: destination)
                }
            } moreTools: {
                Text("More tools")
            }
        }
    }

    private func fields(in view: NSView) -> [NSTextField] {
        if let field = view as? NSTextField { return [field] }
        return view.subviews.flatMap { fields(in: $0) }
    }
}
#endif
