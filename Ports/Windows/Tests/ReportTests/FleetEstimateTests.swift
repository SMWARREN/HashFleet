import Foundation
import XCTest
@testable import ReportCore

final class FleetEstimateTests: XCTestCase {
    func testGapsSkewAndFutureReadings() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        var left = SimulatorHistory()
        var right = SimulatorHistory()
        let first = UUID()
        let second = UUID()
        func trend(_ metric: TrendMetric) -> PreviewHistory? {
            SimulatorHistory.fleet([(first, left), (second, right)], window: "15m", now: now, metric: metric)
        }
        let zero = MinerInfo(raw: ["hashRate": .number(0), "power": .number(0)])
        let active = MinerInfo(raw: ["hashRate": .number(100), "power": .number(7)])
        left.record(zero, observedAt: now.addingTimeInterval(-300))
        XCTAssertEqual(trend(.hashrate)?.count, 0)
        right.record(zero, observedAt: now.addingTimeInterval(-270))
        left.record(active, observedAt: now.addingTimeInterval(-120))
        right.record(active, observedAt: now.addingTimeInterval(-89))
        XCTAssertEqual(trend(.hashrate)?.count, 1)
        left.record(active, observedAt: now.addingTimeInterval(-1))
        right.record(MinerInfo(raw: ["hashRate": .number(40)]), observedAt: now)
        right.record(active, observedAt: now.addingTimeInterval(1))
        XCTAssertEqual(trend(.hashrate)?.columns.compactMap { $0 }, [0, 140])
        XCTAssertEqual(trend(.power)?.columns.compactMap { $0 }, [0])
        XCTAssertEqual(trend(.power)?.hours, trend(.hashrate)?.hours)
        XCTAssertNil(trend(.temperature))
    }

    func testForecastRequiresCompleteCoveragePerMetric() throws {
        let active = MinerInfo(raw: ["hashRate": .number(1000), "power": .number(20)])
        let partial = FleetEstimate([active, nil])
        XCTAssertNil(partial.efficiency)
        XCTAssertNil(partial.cost(rate: 1, days: 1))
        XCTAssertNil(partial.probability(difficulty: 1e14, days: 30))
        let mixed = FleetEstimate([active, MinerInfo(raw: ["power": .number(0)])])
        XCTAssertEqual(mixed.watts, 20)
        XCTAssertNil(mixed.hashrate)
        XCTAssertNil(mixed.efficiency)
        let complete = FleetEstimate([active, active])
        XCTAssertEqual(complete.efficiency, 20)
        XCTAssertEqual(try XCTUnwrap(complete.cost(rate: 0.15, days: 30)), 4.32, accuracy: 1e-9)
        XCTAssertEqual(complete.cost(rate: 0, days: 365), 0)
        XCTAssertNil(complete.cost(rate: .infinity, days: 30))
        XCTAssertNil(complete.cost(rate: -1, days: 1))
        XCTAssertNotNil(complete.probability(difficulty: 1e14, days: 1))
    }
}
