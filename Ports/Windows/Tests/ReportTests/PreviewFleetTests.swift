import Foundation
import XCTest
@testable import ReportCore

final class PreviewFleetTests: XCTestCase {
    func testImmutableIdentityAndTotals() throws {
        let fleet = PreviewFleet()
        XCTAssertEqual(fleet.miners.map(\.name), ["Workshop Gamma", "Office Gamma", "Little Supra"])
        XCTAssertEqual(fleet.visible(search: " GAMMA ", order: .name).map(\.id), [2, 1])
        XCTAssertEqual(fleet.visible(search: "", order: .temperature).map(\.id), [3, 2, 1])
        XCTAssertEqual(fleet.visible(search: "", order: .rate).map(\.id), [1, 2, 3])
        XCTAssertTrue(fleet.visible(search: "no such miner", order: .name).isEmpty)
        XCTAssertEqual(fleet.miners.map(\.id), [1, 2, 3])
        XCTAssertEqual(fleet.hashrate, 3_020)
        XCTAssertEqual(try XCTUnwrap(fleet.watts), 50.8, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(fleet.efficiency), 50.8 / 3.02, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(fleet.kWhPerDay), 1.2192, accuracy: 0.0001)
        XCTAssertNil(fleet.probability(difficulty: 0, days: 1))
        XCTAssertNil(fleet.probability(difficulty: 1e14, days: 0))
        XCTAssertGreaterThan(try XCTUnwrap(fleet.probability(difficulty: 1e14, days: 30)), 0)
        for miner in fleet.miners {
            XCTAssertGreaterThanOrEqual(miner.shares.count, 3)
            XCTAssertTrue(Set(miner.info.raw.keys).isDisjoint(with: [
                "hostname", "macAddr", "ssid", "stratumURL", "stratumUser", "stratumPassword", "pools"
            ]))
        }
    }

    func testDemoWindowAndActivity() throws {
        let fleet = PreviewFleet()
        XCTAssertNil(fleet.history(for: nil, window: "bad"))
        let minute = try XCTUnwrap(fleet.history(for: nil, window: "1m"))
        let hour = try XCTUnwrap(fleet.history(for: nil, window: "1h"))
        let day = try XCTUnwrap(fleet.history(for: nil, window: "24h"))
        XCTAssertEqual(minute.count, 7)
        XCTAssertGreaterThanOrEqual(hour.count, 60)
        XCTAssertGreaterThan(day.count, hour.count)
        XCTAssertEqual(day.columns.count, 48)
        XCTAssertEqual(day.hours.count, 24)
        XCTAssertEqual(day.hours.filter { $0 == nil }.count, 4)
        XCTAssertEqual(day.hours.filter { $0 == 0 }.count, 2)
        XCTAssertEqual(day.hours, minute.hours)
        let detail = try XCTUnwrap(fleet.history(for: fleet.miners.last, window: "1m"))
        XCTAssertLessThan(try XCTUnwrap(detail.maximum), try XCTUnwrap(minute.minimum))
    }

    func testSensorFiltersPreserveGapsAndDoNotChangeHashingHours() throws {
        let fleet = PreviewFleet()
        let watts = try XCTUnwrap(fleet.history(for: nil, window: "1h", metric: .power))
        XCTAssertEqual(watts.count, 1)
        XCTAssertEqual(watts.mean, fleet.watts)
        let temp = try XCTUnwrap(fleet.history(for: fleet.miners[1], window: "1m", metric: .temperature))
        XCTAssertEqual(temp.mean, 56)
        XCTAssertEqual(temp.hours.count, 24)
        XCTAssertEqual(temp.hours.filter { $0 == nil }.count, 4)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        var lab = SimulatorHistory()
        lab.record(MinerInfo(raw: ["temp": .number(0), "power": .number(0)]), observedAt: now)
        lab.record(MinerInfo(raw: ["temp": .number(48), "power": .number(20)]), observedAt: now.addingTimeInterval(5))
        let end = now.addingTimeInterval(10)
        XCTAssertEqual(lab.history(window: "1m", now: end, metric: .power)?.mean, 10)
        XCTAssertEqual(lab.history(window: "1m", now: end, metric: .temperature)?.mean, 48)
        XCTAssertEqual(lab.history(window: "1m", now: end)?.count, 0)
    }

    func testSimulatorDoesNotBorrowDemoOrTurnMissingIntoZero() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        var lab = SimulatorHistory()
        lab.record(MinerInfo(raw: [:]), observedAt: now)
        XCTAssertNil(lab.history(window: "24h", now: now)?.mean)
        lab.record(MinerInfo(raw: ["hashRate": .number(0)]), observedAt: now)
        lab.record(MinerInfo(raw: ["hashRate": .number(999)]), observedAt: now)
        let later = now.addingTimeInterval(90)
        lab.record(MinerInfo(raw: ["hashRate": .number(5)]), observedAt: later)
        XCTAssertEqual(lab.history(window: "1m", now: later)?.mean, 5)
        let full = try XCTUnwrap(lab.history(window: "15m", now: later))
        XCTAssertEqual(full.mean, 2.5)
        XCTAssertEqual(full.columns.compactMap { $0 }, [0, 5])
        XCTAssertEqual(lab.history(window: "1m", now: now)?.count, 1)
        XCTAssertEqual(lab.history(window: "24h", now: now.addingTimeInterval(90_000))?.count, 0)
    }
}
