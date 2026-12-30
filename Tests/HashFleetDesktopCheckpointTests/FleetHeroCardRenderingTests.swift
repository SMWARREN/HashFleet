#if SWIFT_PACKAGE && os(macOS)
import AppKit
import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

@MainActor
struct FleetHeroCardRenderingTests {
    @Test func originalDemoReadingsReachTheMountedHeroAtBothSizes() throws {
        let suite = "HashFleet.HeroTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = FleetStore(defaults: defaults)
        store.loadDemo()
        let total = FleetHistoryKind.sha256.totals(devices: store.visibleDevices, snapshots: store.snapshots)
        let harness = DesktopCompatibilityHarness(view: card(total.hashrate, power: store.powerReading, isDemo: true))
        harness.layout(width: 924, height: nil)

        let shown = try #require(views("dashboard.fleetHashrate", in: harness.root).only as? NSTextField)
        #expect(shown.stringValue == "3.02")
        #expect(shown.accessibilityLabel() == "Fleet hashrate, 3.02 TH/s, SHA-256, simulated")
        #expect(views("dashboard.fleetStatus", in: harness.root).compactMap { $0.accessibilityLabel() } == ["3 sample miners"])
        #expect(views("dashboard.fleetPowerChip", in: harness.root).compactMap { $0.accessibilityLabel() } == ["Fleet power, 51 watts"])
        #expect(views("dashboard.fleetArtwork", in: harness.root).only is DesktopFleetArtView)

        harness.layout(width: 275, height: nil, textScale: 2)
        let larger = try #require(views("dashboard.fleetHashrate", in: harness.root).only as? NSTextField)
        #expect(larger.accessibilityLabel() == shown.accessibilityLabel())
        #expect(larger.convert(larger.bounds, to: harness.root).maxX <= harness.root.bounds.maxX)
        #expect(views("dashboard.fleetArtwork", in: harness.root).isEmpty)
        #expect(!harness.window.isVisible)
    }

    @Test func unreportedZeroAndSubtotalRemainDistinctInTheMountedHero() throws {
        let missing = FleetMetricTotal(value: 0, reporting: 0, online: 3)
        let zero = FleetMetricTotal(value: 0, reporting: 3, online: 3)
        let subset = FleetMetricTotal(value: 540, reporting: 1, online: 3)
        let powerSubset = FleetMetricTotal(value: 12.4, reporting: 1, online: 3)
        let harness = DesktopCompatibilityHarness(view: card(missing))
        harness.layout(width: 530, height: nil)

        let absent = try #require(views("dashboard.fleetHashrate", in: harness.root).only as? NSTextField)
        #expect(absent.stringValue == "Not reported")
        #expect(absent.accessibilityLabel() == "Fleet hashrate, not reported")
        #expect(views("dashboard.fleetPowerChip", in: harness.root).isEmpty)
        #expect(views("dashboard.fleetHashrateNote", in: harness.root).count == 1)

        harness.layout(width: 530, height: nil, view: card(zero, power: zero))
        let reported = try #require(views("dashboard.fleetHashrate", in: harness.root).only as? NSTextField)
        #expect(reported.stringValue == FleetFormat.hashrate(0))
        #expect(reported.accessibilityLabel() == "Fleet hashrate, \(FleetFormat.hashrate(0)) \(FleetFormat.hashrateUnit(0)), SHA-256")
        #expect(views("dashboard.fleetHashrateNote", in: harness.root).isEmpty)
        #expect(views("dashboard.fleetPowerChip", in: harness.root).only?.accessibilityLabel() == "Fleet power, 0 watts")

        harness.layout(width: 530, height: nil, view: card(subset, power: powerSubset))
        #expect(views("dashboard.fleetHashrate", in: harness.root).only?.accessibilityLabel()
            == "Fleet hashrate, 540 GH/s, SHA-256, subtotal from 1 of 3 online miners")
        let power = try #require(views("dashboard.fleetPowerChip", in: harness.root).only as? NSTextField)
        // The original hero rounds to whole watts, unlike the per-miner power row.
        #expect(power.stringValue == "Power: 12 W subtotal")
        #expect(power.accessibilityLabel() == "Reported power subtotal, 12 watts")
        #expect(views("dashboard.fleetHashrateNote", in: harness.root).count == 1)
    }

    @Test func loadingIsNotAnnouncedAsAMissingOrMeasuredValue() throws {
        let harness = DesktopCompatibilityHarness(view: card(.empty, loading: true, adaptive: false))
        harness.layout(width: 280, height: nil)
        #expect(views("dashboard.fleetHashrate", in: harness.root).only?.accessibilityLabel() == "Loading fleet hashrate")
        #expect(views("dashboard.fleetStatus", in: harness.root).only?.accessibilityLabel() == "Connecting to miners…")
        #expect(views("dashboard.fleetHashrateNote", in: harness.root).isEmpty)
        #expect(views("dashboard.fleetPowerChip", in: harness.root).isEmpty)
        harness.layout(width: 280, height: nil, view: card(.empty, adaptive: false))
        #expect(views("dashboard.fleetHashrate", in: harness.root).only?.accessibilityLabel() == "Fleet hashrate, not reported")
    }

    private func card(_ rate: FleetMetricTotal, power: FleetMetricTotal = .empty, isDemo: Bool = false,
                      loading: Bool = false, adaptive: Bool = true) -> FleetHeroCard {
        FleetHeroCard(hashrate: rate, power: power, onlineCount: 3, deviceCount: 3, isDemo: isDemo,
                      isRefreshing: loading, isInitialLoading: loading, realtimeMonitoring: false,
                      liveConnectionCount: 0, liveFallbackCount: 0, numberFirst: adaptive, adaptiveSurface: adaptive)
    }

    private func views(_ identifier: String, in view: NSView) -> [NSView] {
        (view.accessibilityIdentifier() == identifier ? [view] : [])
            + view.subviews.flatMap { views(identifier, in: $0) }
    }
}

private extension Array {
    var only: Element? { count == 1 ? first : nil }
}
#endif
