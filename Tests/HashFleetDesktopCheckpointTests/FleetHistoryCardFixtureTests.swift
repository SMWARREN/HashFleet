import HashFleetCore
import Foundation
import Testing
@testable import HashFleetDesktopCompatibility
#if os(macOS)
import AppKit
import AppKitBackend
#endif

/// Exercises the actual card data path used by DashboardView+Sections, not a second chart model.
@MainActor
struct FleetHistoryCardFixtureTests {
    @Test func originalCardKeepsSelectedRecentRangeAndSharedFleetAggregation() {
        let devices = DemoFleet.devices
        let snapshots = DemoFleet.snapshots(for: devices)
        let card = FleetHistoryCard(
            devices: devices, snapshots: snapshots, isDemo: true,
            initialRecentRange: .oneMinute, isCompactDashboard: false,
            dashboardMode: .full, numberFirst: true
        )

        #expect(card.recentRange == .oneMinute)
        #expect(card.displayMode == .fleet)
        let page = card.pageData(for: .daily, cache: FleetHistoryPageCache())
        #expect(!page.histories.isEmpty)
        #expect(page.histories.first?.points.isEmpty == false)
        #expect(page.segments?.isEmpty == false)
    }

    @Test func originalCardDoesNotTurnMissingMinerHistoryIntoAZeroReading() {
        let devices = DemoFleet.devices
        var snapshots = DemoFleet.snapshots(for: devices)
        if let missingDevice = devices.last, var snapshot = snapshots[missingDevice.id] {
            snapshot.history = []
            snapshots[missingDevice.id] = snapshot
        }
        let card = FleetHistoryCard(
            devices: devices, snapshots: snapshots, isDemo: true,
            initialRecentRange: .oneMinute, dashboardMode: .full, numberFirst: true
        )

        let page = card.pageData(for: .daily, cache: FleetHistoryPageCache())
        #expect(page.segments?.isEmpty == true)
        #expect(page.histories.isEmpty)
    }

    #if os(macOS)
    @Test func historyOptionsMeasureFiniteButtonsWithAndWithoutComparison() throws {
        for comparison in [true, false] {
            let sheet = FleetHistoryOptionsSheet(showsComparison: comparison, window: .init(get: { .daily }, set: { _ in }),
                                                displayMode: .init(get: { .fleet }, set: { _ in }))
            let harness = DesktopCompatibilityHarness(view: sheet)
            for width in [520.0, 360.0] {
                harness.layout(width: width, height: comparison ? 452 : 362)
                var ids = HistoryWindow.savedRanges.map { "dashboard.historyRange.\($0.identifier)" }
                ids.append("historyOptions.close")
                if comparison {
                    ids += FleetHistoryDisplay.allCases.map { "historyOptions.chartView.\($0.rawValue)" }
                }
                for id in ids {
                    let button = try #require(view(id, in: harness.root))
                    #expect(button.bounds.width > 0 && button.bounds.width <= width)
                    #expect(button.bounds.height >= 44 && button.bounds.height.isFinite)
                }
            }
        }
    }

    @Test func fullMinerRangesStayOnOneLineWhenTheCardHasRoom() throws {
        let devices = Array(DemoFleet.devices.prefix(1))
        let card = FleetHistoryCard(devices: devices, snapshots: DemoFleet.snapshots(for: devices),
                                    isDemo: true, initialDisplay: .miners, isMinerDetail: true,
                                    dashboardMode: .full, numberFirst: false)
        let harness = DesktopCompatibilityHarness(view: card)
        for width in [924.0, 668.0] {
            harness.layout(width: width, height: nil)
            let frames = try ["dashboard.historyRange.oneMinute", "dashboard.historyRange.hour",
                              "dashboard.historyRange.fiveHours", "dashboard.historyDisplay"].map { id in
                let control = try #require(view(id, in: harness.root))
                return control.convert(control.bounds, to: harness.root)
            }
            for (left, right) in zip(frames, frames.dropFirst()) {
                #expect(left.maxX <= right.minX)
                #expect(abs(left.midY - right.midY) <= 1)
            }
        }
    }

    @Test func mountedMinerUsesSavedTemperatureAndMeasuredZeroPowerOnlyWhenAllowed() async throws {
        let miner = MinerDevice(name: "Sensor fixture", address: "sensor-fixture.invalid")
        let database = MinerTelemetryDatabase(inMemory: true)
        let observed = Date.now.addingTimeInterval(-20)
        database.recordReading(minerId: miner.id.uuidString, timestamp: observed,
                               reading: MinerReadingInput(power: 0, temp: 57))
        database.recordReading(minerId: "irrelevant-fixture", timestamp: observed,
                               reading: MinerReadingInput(power: 99, temp: 99))
        await database.flushReadings()

        let card = FleetHistoryCard(devices: [miner], snapshots: [:], isDemo: false, initialDisplay: .miners,
                                    initialRecentRange: .hour, database: database, isMinerDetail: true)
        let harness = DesktopCompatibilityHarness(view: card)
        func layout() { harness.layout(width: 670, height: 520) }
        func select(_ metric: MinerHistoryMetric) throws {
            let button = try #require(view("detail.historyMetric.\(metric.rawValue)", in: harness.root) as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layout()
        }
        func latest() -> NSTextField? { view("detail.sensorHistoryChart", in: harness.root) as? NSTextField }

        layout()
        try select(.temperature)
        let deadline = ContinuousClock.now + .seconds(3)
        while latest() == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
            layout()
        }
        #expect(latest()?.stringValue == "Latest in this range: 57 °C")
        #expect(latest()?.accessibilityLabel()?.contains("Latest 57 degrees Celsius") == true)
        try select(.power)
        #expect(latest()?.stringValue == "Latest in this range: 0 W")
        #expect(latest()?.accessibilityLabel()?.contains("Latest 0 watts") == true)

        let offline = FleetHistoryCard(devices: [miner], snapshots: [:], isDemo: false, initialDisplay: .miners,
                                       database: database, isMinerDetail: true, allowsSavedHistory: false)
        harness.layout(width: 670, height: 520, view: offline)
        try select(.temperature)
        #expect(latest() == nil)
        #expect(view("detail.sensorHistoryEmpty.title", in: harness.root) != nil)
        #expect(!harness.window.isVisible)
    }

    @Test func mountedCardChangesRangeAndCanClearARealChartReading() throws {
        let devices = DemoFleet.devices
        let card = FleetHistoryCard(devices: devices, snapshots: DemoFleet.snapshots(for: devices), isDemo: true,
                                    dashboardMode: .full, numberFirst: true)
        let harness = DesktopCompatibilityHarness(view: card)
        harness.layout(width: 540, height: nil)
        let rangeID = "dashboard.historyRange.hour"
        let range = try #require(view(rangeID, in: harness.root) as? NSCustomButton)
        // Pinned AppKitBackend does not expose a custom view-label's name. WinUI sets
        // AutomationProperties.Name directly; the harness still checks role, value and action.
        #expect(range.accessibilityRole() == .button)
        #expect(range.accessibilityPerformPress())
        harness.layout(width: 540, height: nil)
        #expect(view(rangeID, in: harness.root)?.accessibilityValue() as? String == "Selected")
        let plot = try #require(view("dashboard.historyChart", in: harness.root) as? DesktopHistoryPlotControl)
        #expect((plot.accessibilityValue() as? String)?.hasPrefix("Last hour.") == true)

        let key = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                               windowNumber: harness.window.windowNumber, context: nil,
                                               characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 115))
        plot.keyDown(with: key) // Home selects the chart's first actual reading.
        harness.layout(width: 540, height: nil)
        #expect((plot.accessibilityValue() as? String)?.contains("Selected reading at") == true)
        let clear = try #require(view("dashboard.historySelection.clear", in: harness.root) as? NSCustomButton)
        #expect(clear.accessibilityPerformPress())
        harness.layout(width: 540, height: nil)
        #expect(view("dashboard.historySelection.clear", in: harness.root) == nil)
        #expect((plot.accessibilityValue() as? String)?.hasPrefix("Last hour.") == true)
    }

    private func view(_ identifier: String, in root: NSView) -> NSView? {
        var pending = [root]
        while let candidate = pending.popLast() {
            if candidate.accessibilityIdentifier() == identifier { return candidate }
            pending.append(contentsOf: candidate.subviews)
        }
        return nil
    }
    #endif
}
