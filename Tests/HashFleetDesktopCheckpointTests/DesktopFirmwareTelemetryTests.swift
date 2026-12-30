import Foundation
import Testing
@testable import HashFleetDesktopCompatibility
#if os(macOS)
import AppKit
import AppKitBackend
import HashFleetCore
import SwiftCrossUI
#endif

@MainActor
@Suite(.serialized)
struct DesktopFirmwareTelemetryTests {
    @Test func activityDistinguishesMissingHoursFromObservedZero() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 100 * 3600 + 900)
        let points: [HashratePoint] = [(-24, 1), (-23, 4), (-3, Double.nan), (-2, -1), (-1, 0), (0, 1), (0, 0), (1, 2)].map {
            HashratePoint(date: now.addingTimeInterval(Double($0.0) * 3600), value: $0.1)
        }
        let values = DesktopMinerActivity.buckets(points, now: now, calendar: calendar)
        #expect(values == [1] + Array(repeating: -1, count: 21) + [0, 1])
    }

    @Test func projectionUsesOnlyRealObservationsAndLeavesGaps() throws {
        let single = FirmwareTelemetrySparklineGeometry(values: [0], nominal: 8, width: 164, height: 64)
        #expect(single.points.count == 1)
        #expect(single.points.first?.x == 82)
        #expect(single.radius(at: 0) == 3)
        #expect(single.reference?.count == 2)
        let gap = FirmwareTelemetrySparklineGeometry(values: [0, .nan, 8, .greatestFiniteMagnitude],
                                                      nominal: nil, width: 164, height: 64)
        #expect(gap.runs.map(\.count) == [1, 2])
        let expectedX: [Double] = [6, 6 + 304.0 / 3, 158]
        #expect(gap.points.map(\.x) == expectedX)
        #expect(gap.points.allSatisfy { $0.y.isFinite && (6.0...58.0).contains($0.y) })
        let missing = FirmwareTelemetrySparklineGeometry(values: [.nan, -1, .infinity], nominal: 8,
                                                         width: 164, height: 64)
        #expect(missing.points.isEmpty && missing.grid.isEmpty && missing.reference == nil)
        let tooSmall = FirmwareTelemetrySparklineGeometry(values: [8], nominal: nil, width: 10, height: 64)
        #expect(tooSmall.points.isEmpty)
    }

    #if os(macOS)
    @Test func nativeSparklinePaintsOneDotWithoutInventingAFlatSeries() throws {
        func paintedColumns(_ values: [Double]) throws -> [Int] {
            let harness = DesktopCompatibilityHarness(view: FirmwareTelemetrySparkline(values: values, nominal: 140)
                .frame(width: 164, height: 64).preferredColorScheme(.dark))
            harness.layout(width: 164, height: 64)
            let image = try #require(harness.root.bitmapImageRepForCachingDisplay(in: harness.root.bounds))
            harness.root.cacheDisplay(in: harness.root.bounds, to: image)
            let pixels = (0..<image.pixelsWide).filter { x in
                (0..<image.pixelsHigh).contains { y in
                    guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.genericRGB) else { return false }
                    return color.alphaComponent > 0.65 && color.redComponent - color.greenComponent > 0.15
                        && color.greenComponent - color.blueComponent > 0.15
                }
            }
            return Set(pixels.map { $0 * 164 / image.pixelsWide }).sorted()
        }
        let first = try paintedColumns([120])
        #expect((4...9).contains(first.count), "A single 6-point marker should occupy only a few columns: \(first)")
        #expect(first.allSatisfy { (76...88).contains($0) }, "Marker columns: \(first)")
        #expect(try paintedColumns([115, 120, 124]).count > 125)
        #expect(try paintedColumns([.nan, -1]).isEmpty)
    }

    @Test func workspaceOpensOriginalPageSamplesFreshSnapshotsAndRemasksTheNextMiner() async throws {
        let resources = DesktopDemoResources()
        let first = try #require(resources.store.devices.first)
        let second = try #require(resources.store.devices.dropFirst().first)
        let now = Date()
        let payout = "1FixtureOnlyNeverUseAsAnActualPayoutAddress"
        let secret = "FixtureOnlyPoolPassword"
        let graphID = "detail.asicGraph.0.0"
        func put(_ device: MinerDevice, timestamp: Int, uptime: Int, rates: [Double],
                 version: String = "fixture-a", cached: Bool = false, error: String? = nil, reconnecting: Bool = false) {
            let raw: [String: JSONValue] = [
                "hashRate": .number(130), "expectedHashrate": .number(140),
                "hashrateMonitor": .object(["asics": .array([.object(["domains": .array(rates.map { .number($0) })])])]),
                "version": .string(version), "uptimeSeconds": .integer(Int64(uptime)),
                "isUsingFallbackStratum": .bool(false), "stratumTLS": .integer(1),
                "stratumURL": .string("solo.ckpool.org"), "stratumUser": .string(payout),
                "stratumPassword": .string(secret), "primaryPoolError": .string("Rejected \(payout) / \(secret)")
            ]
            let observedAt = now.addingTimeInterval(Double(timestamp))
            resources.store.snapshots[device.id] = MinerSnapshot(
                info: MinerInfo(raw: raw), error: error, updatedAt: observedAt, completeSnapshotAt: observedAt,
                isCached: cached, isReconnecting: reconnecting
            )
        }
        put(first, timestamp: -32, uptime: 500, rates: [92, 46])
        put(second, timestamp: -56, uptime: 200, rates: [70])
        let runtime = DesktopFleetRuntime(offline: resources)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime))
        func layout() { harness.layout(width: 1280, height: 912) }
        func waitFor(_ predicate: () -> Bool) async throws {
            let deadline = ContinuousClock.now + .seconds(3)
            repeat {
                try await Task.sleep(for: .milliseconds(20))
                layout()
            } while !predicate() && ContinuousClock.now < deadline
        }
        func press(_ id: String) throws {
            let button = try #require(find(id, in: harness.root) as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layout()
        }
        func summary() -> String { find(graphID, in: harness.root)?.accessibilityLabel() ?? "" }
        func assertSamples(_ count: Int) async throws {
            try await waitFor { summary().contains("\(count) observed samples") }
            #expect(summary().contains("\(count) observed samples"), "\(summary())")
        }

        layout()
        try press("sidebar.destination.miner-\(first.id.uuidString)")
        #expect(find(graphID, in: harness.root) == nil)
        #expect(find("detail.privateAddress.masked", in: harness.root) != nil)
        try verifyPoolDisclosure(harness: harness, press: press, payout: payout, secret: secret)
        try press("detail.privateAddress.reveal")
        #expect(find("detail.privateAddress.value", in: harness.root) != nil)
        try press("detail.firmwareTelemetry.open")
        #expect(find("detail.firmwareTelemetry.miner", in: harness.root) != nil)
        #expect(find("detail.asicGraph.0.1", in: harness.root) != nil)
        try await assertSamples(1)
        #expect(summary().contains("Dashed line shows nominal hashrate"))

        put(first, timestamp: -29, uptime: 503, rates: [94, 48])
        try await assertSamples(2)
        put(first, timestamp: -29, uptime: 503, rates: [99, 45])
        try await assertSamples(2)
        put(first, timestamp: -28, uptime: 504, rates: [97, 50], cached: true)
        try await waitFor { find("detail.firmwareTelemetry.retained", in: harness.root) != nil }
        #expect(find("detail.firmwareTelemetry.retained", in: harness.root) != nil)
        try await assertSamples(2)
        put(first, timestamp: -27, uptime: 505, rates: [96, 50], error: "fixture offline", reconnecting: true)
        try await assertSamples(2)
        put(first, timestamp: -125, uptime: 490, rates: [99, 40])
        try await assertSamples(2)
        put(first, timestamp: -25, uptime: 507, rates: [106, 52], version: "fixture-b")
        try await assertSamples(1)
        put(first, timestamp: -22, uptime: 510, rates: [107, 53], version: "fixture-b")
        try await assertSamples(2)
        put(first, timestamp: -21, uptime: 1, rates: [73, 36], version: "fixture-b")
        try await assertSamples(1)
        put(first, timestamp: -20, uptime: 2, rates: [73, 36, 34], version: "fixture-b")
        try await waitFor { find("detail.asicGraph.0.2", in: harness.root) != nil }
        #expect(find("detail.asicGraph.0.2", in: harness.root) != nil)
        try await assertSamples(1)
        try press("detail.asicTelemetry.disclosure")
        #expect(find(graphID, in: harness.root) == nil)
        try press("detail.asicTelemetry.disclosure")
        try await assertSamples(1)
        try press("workspace.back")
        #expect(find("detail.firmwareTelemetry.miner", in: harness.root) == nil)
        try press("sidebar.destination.miner-\(second.id.uuidString)")
        #expect(find("detail.privateAddress.value", in: harness.root) == nil)
        #expect(find("detail.privateAddress.masked", in: harness.root) != nil)
        try press("detail.firmwareTelemetry.open")
        try await assertSamples(1)
        #expect(find("detail.asicGraph.0.1", in: harness.root) == nil)
        resources.store.snapshots[second.id] = nil
        try await waitFor { find("detail.firmwareTelemetry.unavailable.title", in: harness.root) != nil }
        #expect(find("detail.firmwareTelemetry.unavailable.title", in: harness.root) != nil)
        #expect(resources.store.savedDevices.isEmpty && !resources.store.preferences.telemetryStorageEnabled)
        #expect(!harness.window.isVisible)
    }

    private func verifyPoolDisclosure(
        harness: DesktopCompatibilityHarness<DesktopFleetWorkspace>, press: (String) throws -> Void,
        payout: String, secret: String
    ) throws {
        #expect(find("minerPools.card", in: harness.root) == nil)
        try press("detail.macColumns")
        try press("detail.macColumns")
        try press("detail.coolingDisclosure")
        try press("detail.coolingDisclosure")
        #expect(find("detail.historyMetric.temperature", in: harness.root) == nil)
        try press("detail.historyMetric")
        try press("detail.historyMetric.temperature")
        #expect(find("detail.historyMetric.temperature", in: harness.root) == nil)
        try press("detail.historyMetric")
        try press("detail.historyMetric.hashrate")
        try press("detail.poolsDisclosure")
        let all = descendants(in: harness.root)
        #expect(all.contains { $0.accessibilityIdentifier() == "minerPools.host.0" })
        #expect(all.allSatisfy { !$0.accessibilityIdentifier().contains(payout) })
        #expect(all.compactMap { ($0 as? NSTextField)?.stringValue }.allSatisfy {
            !$0.contains(payout) && !$0.contains(secret)
        })
    }

    private func find(_ identifier: String, in view: NSView) -> NSView? {
        if view.accessibilityIdentifier() == identifier { return view }
        for child in view.subviews {
            if let match = find(identifier, in: child) { return match }
        }
        return nil
    }

    private func descendants(in view: NSView) -> [NSView] {
        [view] + view.subviews.flatMap { descendants(in: $0) }
    }

    #endif
}
