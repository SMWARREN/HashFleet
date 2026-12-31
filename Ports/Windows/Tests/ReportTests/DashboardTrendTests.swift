import Foundation
import XCTest
@testable import ReportCore

final class DashboardTrendTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testDemoUsesSameSamplesAndScaleAsHistory() throws {
        let fleet = PreviewFleet()
        let minute = try XCTUnwrap(fleet.trend(window: "1m"))
        XCTAssertEqual(minute.count, 7)
        XCTAssertEqual(minute.unit, "TH/s")
        XCTAssertEqual(minute.end.timeIntervalSince(minute.start), 60)
        XCTAssertNil(fleet.trend(window: "invalid"))
        for window in PreviewHistory.windows {
            let trend = try XCTUnwrap(fleet.trend(window: window))
            XCTAssertEqual(trend.count, fleet.history(for: nil, window: window)?.count)
            let marks = trend.lines.flatMap { $0 }
            XCTAssertLessThanOrEqual(marks.count, FleetHistoryPresentation.dashboardChartPointBudget)
            XCTAssertTrue(marks.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
        }
    }

    func testMissingAlignedObservationBreaksLineEvenInsideFiveMinutes() throws {
        var first = SimulatorHistory()
        var second = SimulatorHistory()
        let ids = (UUID(), UUID())
        let zero = MinerInfo(raw: ["hashRate": .number(0)])
        for offset in [-90, -45, 0, 5] {
            let time = now.addingTimeInterval(Double(offset))
            first.record(zero, observedAt: time)
            if offset != -45 { second.record(zero, observedAt: time) }
        }
        let fleet = [(ids.0, first), (ids.1, second)]
        let trend = try XCTUnwrap(SimulatorHistory.trend(fleet, window: "15m", now: now))
        XCTAssertEqual(trend.count, 2)
        XCTAssertEqual(trend.lines.map(\.count), [1, 1])
        XCTAssertEqual(trend.lines.last?.last?.x, 1)
        XCTAssertEqual(trend.lines.last?.last?.y, 1)
        XCTAssertEqual(SimulatorHistory.trend(fleet, window: "1m", now: now)?.count, 1)
        XCTAssertNil(SimulatorHistory.trend([(ids.0, first), (ids.1, SimulatorHistory())], window: "1m", now: now))
        XCTAssertNil(SimulatorHistory.trend([], window: "1h", now: now))
        XCTAssertNil(SimulatorHistory.trend(fleet, window: "1h", now: now.addingTimeInterval(7200)))
    }

    func testShareLegendNeedsCompleteUniqueRatesAndNeverInventsZero() {
        let fleet = PreviewFleet()
        let shares = DashboardShare.slices(fleet.miners.map { ($0.deviceID, $0.name, $0.rate) })
        XCTAssertEqual(shares.map(\.name), fleet.miners.map(\.name))
        XCTAssertEqual(shares.reduce(0) { $0 + $1.fraction }, 1, accuracy: 1e-12)
        XCTAssertEqual(shares.first?.rate, "1.22 TH/s")
        XCTAssertEqual(Set(shares.map(\.rgb)).count, 3)
        let id = UUID()
        for invalid: Double? in [nil, -1, .infinity, .nan] {
            XCTAssertTrue(DashboardShare.slices([(id, "A", 100), (UUID(), "B", invalid)]).isEmpty)
        }
        XCTAssertTrue(DashboardShare.slices([(id, "A", 100), (id, "A", 100)]).isEmpty)
        XCTAssertTrue(DashboardShare.slices([(id, "A", 0)]).isEmpty)
        XCTAssertEqual(DashboardShare.slices([(id, "A", 0), (UUID(), "B", 40)]).first?.fraction, 1)
    }
}
