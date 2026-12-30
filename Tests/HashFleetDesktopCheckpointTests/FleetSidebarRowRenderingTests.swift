#if os(macOS)
import AppKit
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct FleetSidebarRowRenderingTests {
    @Test func presentsTheOriginalDemoRowWithStableNativeLabelsAtSidebarWidths() throws {
        let devices = DemoFleet.devices
        let device = try #require(devices.first)
        let snapshot = DemoFleet.snapshots(for: devices)[device.id]
        let view = MinerSidebarRow(device: device, snapshot: snapshot, isDemo: true, isLive: false)
        let harness = DesktopCompatibilityHarness(view: view)
        harness.layout(width: 300, height: nil)

        let identifiers = ["name", "address", "hashrate", "temperature"].map {
            "sidebar.miner.\(device.id.uuidString).\($0)"
        }
        let original = fields(in: harness.root)
        #expect(original.map { $0.accessibilityIdentifier() } == identifiers)
        #expect(original.map(\.stringValue) == [device.name, device.address, FleetFormat.hashrateWithUnit(1218), "53°C"])
        #expect(original.allSatisfy { $0.accessibilityLabel() == $0.stringValue })
        #expect(original.prefix(3).allSatisfy { $0.maximumNumberOfLines == 1 })
        let rate = try #require(original.first { $0.accessibilityIdentifier().hasSuffix(".hashrate") })
        let rateFont = try #require(rate.attributedStringValue.attribute(.font, at: 0, effectiveRange: nil) as? NSFont)
        #expect(rateFont.isFixedPitch)

        let menu = try #require(contextMenu(in: harness.root))
        #expect(menu.items.map(\.title) == ["Copy Address", "Open Web Interface"])
        #expect(menu.items.first?.representedObject as? String == device.address)
        #expect(menu.items.last?.representedObject as? URL == (try? device.validatedURL()))

        for width in [244.0, 384.0, 300.0] {
            harness.layout(width: width, height: nil)
            #expect(fields(in: harness.root) == original)
            #expect(contextMenu(in: harness.root) === menu)
            for field in original {
                let container = try #require(field.superview)
                let rect = container.convert(field.alignmentRect(forFrame: field.frame), to: harness.root)
                #expect(rect.minX >= -0.01 && rect.maxX <= width + 0.01, "Unexpected alignment rect \(rect)")
            }
        }
        #expect(!harness.window.isVisible)
    }

    @Test func updatesHotAndStaleRowsWithoutAnnouncingCachedReadingsAsCurrent() throws {
        let device = try #require(DemoFleet.devices.first)
        let info = MinerInfo(raw: ["hashRate": .number(1218), "temp": .number(70)])
        func row(_ snapshot: MinerSnapshot, demo: Bool = false) -> MinerSidebarRow {
            MinerSidebarRow(device: device, snapshot: snapshot, isDemo: demo, isLive: !demo)
        }
        let hot = MinerSnapshot(info: info)
        let harness = DesktopCompatibilityHarness(view: row(hot))
        harness.layout(width: 300, height: nil)
        let before = fields(in: harness.root)
        #expect(before.map(\.stringValue) == [device.name, device.address, FleetFormat.hashrateWithUnit(1218), "Hot 70°C"])
        #expect(before.last?.accessibilityLabel() == "Running hot, 70 degrees Celsius")

        harness.layout(width: 300, height: nil, view: row(MinerSnapshot(info: info, error: "Fixture timeout")))
        let offline = fields(in: harness.root)
        #expect(offline.map(\.stringValue) == [device.name, device.address, "Offline"])
        #expect(offline.last?.accessibilityLabel() == "Offline")
        #expect(Array(offline.prefix(2)) == Array(before.prefix(2)))

        harness.layout(width: 300, height: nil, view: row(hot, demo: true))
        #expect(fields(in: harness.root).map(\.stringValue) == [device.name, device.address, FleetFormat.hashrateWithUnit(1218), "70°C"])
    }

    @Test func missingReadingsRemainDistinctFromAnUninitializedMinerAndRemoveAnInvalidLink() throws {
        let device = try #require(DemoFleet.devices.first)
        let emptySnapshot = MinerSnapshot(info: MinerInfo(raw: [:]))
        let first = MinerSidebarRow(device: device, snapshot: emptySnapshot, isDemo: false, isLive: false)
        let harness = DesktopCompatibilityHarness(view: first)
        harness.layout(width: 300, height: nil)
        #expect(fields(in: harness.root).map(\.stringValue) == [device.name, device.address, "Not reported"])
        let menu = try #require(contextMenu(in: harness.root))

        var invalid = device
        invalid.address = "miner-demo.invalid/extra"
        let second = MinerSidebarRow(device: invalid, snapshot: nil, isDemo: false, isLive: false)
        harness.layout(width: 300, height: nil, view: second)
        #expect(fields(in: harness.root).map(\.stringValue) == [device.name, invalid.address, "\u{2014}"])
        #expect(contextMenu(in: harness.root) === menu)
        #expect(menu.items.map(\.title) == ["Copy Address"])
        #expect(menu.items.first?.representedObject as? String == invalid.address)

        harness.layout(width: 300, height: nil, view: first)
        #expect(contextMenu(in: harness.root) === menu)
        #expect(menu.items.map(\.title) == ["Copy Address", "Open Web Interface"])
    }

    private func fields(in view: NSView) -> [NSTextField] {
        if let field = view as? NSTextField { return [field] }
        return view.subviews.flatMap { fields(in: $0) }
    }

    private func contextMenu(in view: NSView) -> NSMenu? {
        view.menu ?? view.subviews.lazy.compactMap { contextMenu(in: $0) }.first
    }
}
#endif
