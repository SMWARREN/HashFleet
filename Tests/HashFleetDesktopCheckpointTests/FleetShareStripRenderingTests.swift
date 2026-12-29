#if os(macOS)
import AppKit
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct FleetShareStripRenderingTests {
    @Test func mountsTheProductionDemoLabelsWithStableAccessibilityIDs() throws {
        let devices = DemoFleet.devices
        let slices = FleetHashrateShare.slices(devices: devices, snapshots: DemoFleet.snapshots(for: devices))
        let harness = DesktopCompatibilityHarness(view: FleetHashrateShareStrip(slices: slices, adaptiveSurface: true))
        harness.layout(width: 892, height: nil)
        let fields = textFields(in: harness.root)
        let heading = try #require(fields.first { $0.accessibilityIdentifier() == "dashboard.hashrateShare" })
        #expect(heading.stringValue == "Share by miner")
        #expect(heading.accessibilityLabel() == "Hashrate share by miner")
        #expect(fontSize(of: heading) == 17)
        // The backend positions AppKit's alignment rectangle, which excludes the field's native edge inset.
        let headingContainer = try #require(heading.superview)
        let headingLayout = headingContainer.convert(heading.alignmentRect(forFrame: heading.frame), to: harness.root)
        #expect(headingLayout.minX == FleetSurfaceSpacing.cardInset)
        let entries = legendFields(in: harness.root)
        #expect(entries.map(\.stringValue) == slices.map { "\($0.name) \($0.percentageString)" })
        #expect(entries.map { $0.accessibilityIdentifier() } == slices.map {
            "dashboard.hashrateShare.miner.\($0.id.uuidString)"
        })
        #expect(entries.allSatisfy { fontSize(of: $0) == 13 })
        #expect(fields.filter { $0.stringValue == "●" }.count == 3)
        #expect(fields.filter { $0.stringValue == "●" }.allSatisfy { !$0.isAccessibilityElement() })
        #expect(!harness.window.isVisible)
    }

    @Test func theThreeDemoSegmentsFillTheInsetTrackWithoutOverflow() throws {
        let devices = DemoFleet.devices
        let slices = FleetHashrateShare.slices(devices: devices, snapshots: DemoFleet.snapshots(for: devices))
        let harness = DesktopCompatibilityHarness(view: FleetHashrateShareStrip(slices: slices, adaptiveSurface: true))
        for width in [892.0, 891.0, 200.0] {
            harness.layout(width: width, height: nil)
            let tooltips = slices.map { "\($0.name): \($0.percentageString) · \($0.formattedHashrate)" }
            let segments = try tooltips.map { tooltip in
                try #require(descendant(in: harness.root, withTooltip: tooltip))
            }
            let frames = segments.map { $0.convert($0.bounds, to: harness.root) }
            #expect(frames.allSatisfy { $0.height == 8 })
            #expect(frames[0].minX == FleetSurfaceSpacing.cardInset)
            #expect(frames[1].minX - frames[0].maxX == 2)
            #expect(frames[2].minX - frames[1].maxX == 2)
            // Conversion through native view transforms can introduce floating-point noise.
            let rightEdgeError = frames[2].maxX - (CGFloat(width) - FleetSurfaceSpacing.cardInset)
            #expect(abs(rightEdgeError) < 0.01, "Track frames: \(frames)")
        }
    }

    @Test func omitsTheEntireCardWithFewerThanTwoShares() {
        let devices = DemoFleet.devices
        let slices = FleetHashrateShare.slices(devices: devices, snapshots: DemoFleet.snapshots(for: devices))
        for count in [0, 1] {
            let harness = DesktopCompatibilityHarness(view: FleetHashrateShareStrip(slices: Array(slices.prefix(count))))
            harness.layout(width: 892, height: nil)
            #expect(textFields(in: harness.root).isEmpty)
            #expect(harness.root.bounds.height == 0)
        }
    }

    @Test func largeTextStacksLegendWithoutReplacingItsNativeLabels() throws {
        let devices = DemoFleet.devices
        let slices = FleetHashrateShare.slices(devices: devices, snapshots: DemoFleet.snapshots(for: devices))
        let harness = DesktopCompatibilityHarness(view: FleetHashrateShareStrip(slices: slices, adaptiveSurface: true))
        func frames(_ fields: [NSTextField]) -> [NSRect] {
            fields.map { $0.convert($0.bounds, to: harness.root) }
        }

        harness.layout(width: 892, height: nil)
        let original = legendFields(in: harness.root)
        try #require(original.count == 3)
        let normal = frames(original)
        #expect(Set(normal.map(\.maxY)).count == 1, "Row frames: \(normal)")
        #expect(normal[0].maxX < normal[1].minX && normal[1].maxX < normal[2].minX)

        harness.layout(width: 892, height: nil, textScale: 1.5)
        let expandedFields = legendFields(in: harness.root)
        #expect(expandedFields == original)
        let expanded = frames(expandedFields)
        #expect(Set(expanded.map(\.minX)).count == 1)
        #expect(expanded[0].minY > expanded[1].maxY && expanded[1].minY > expanded[2].maxY,
                "Expanded row frames: \(expanded)")

        harness.layout(width: 200, height: nil)
        let narrow = frames(legendFields(in: harness.root))
        #expect(Set(narrow.map(\.minX)).count == 1)
        #expect(narrow.allSatisfy { $0.maxX <= 200 })

        harness.layout(width: 892, height: nil)
        #expect(legendFields(in: harness.root) == original)
        #expect(frames(original) == normal)
    }

    private func fontSize(of field: NSTextField) -> CGFloat? {
        (field.attributedStringValue.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)?.pointSize
    }

    private func legendFields(in view: NSView) -> [NSTextField] {
        textFields(in: view).filter { $0.accessibilityIdentifier().hasPrefix("dashboard.hashrateShare.miner.") }
    }

    private func textFields(in view: NSView) -> [NSTextField] {
        if let field = view as? NSTextField { return [field] }
        return view.subviews.flatMap { textFields(in: $0) }
    }

    private func descendant(in view: NSView, withTooltip tooltip: String) -> NSView? {
        if view.toolTip == tooltip { return view }
        return view.subviews.lazy.compactMap { descendant(in: $0, withTooltip: tooltip) }.first
    }
}
#endif
