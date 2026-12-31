import Foundation
import HashFleetCore
import XCTest
@testable import ReportCore

final class InsightsTests: XCTestCase {
    func testCoverageAndWeightedRate() throws {
        let complete = MinerInfo(raw: ["sharesAccepted": .number(90), "sharesRejected": .number(10),
                                       "wifiRSSI": .number(-67), "blockFound": .number(0)])
        let zero = MinerInfo(raw: ["sharesAccepted": .number(0), "sharesRejected": .number(1)])
        let partial = MinerInfo(raw: ["sharesAccepted": .number(999), "wifiRssi": .number(0),
                                      "bestDiff": .string("user@private.invalid")])
        let report = FleetInsights([complete, partial, nil, zero])
        XCTAssertEqual(report.paired, 2)
        XCTAssertEqual(report.rows[0].signal, -67)
        XCTAssertEqual(report.rows[0].blocks, 0)
        XCTAssertNil(report.rows[1].best)
        XCTAssertNil(report.rows[1].signal)
        XCTAssertNil(report.rows[2].blocks)
        XCTAssertNil(report.rows[2].estimate.watts)
        XCTAssertEqual(report.rejected, 11)
        XCTAssertEqual(try XCTUnwrap(report.acceptance), 9000.0 / 101, accuracy: 0.001)
        XCTAssertNil(FleetInsights([nil, partial]).accepted)
    }

    func testNoSharesIsNotAPerfectRecord() {
        let zero = MinerInfo(raw: ["sharesAccepted": .number(0), "sharesRejected": .number(0)])
        let report = FleetInsights([zero])
        XCTAssertEqual(report.accepted, 0)
        XCTAssertNil(report.acceptance)
        XCTAssertNil(report.rows[0].fallback)
    }

    func testCompletedMinutesOnlyWithoutInterpolation() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let start = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        var first = SimulatorHistory()
        var second = SimulatorHistory()
        for (seconds, watts) in [(-5.0, 200.0), (1, 20), (20, 40), (130, 0), (240, 100)] {
            first.record(MinerInfo(raw: ["power": .number(watts)]), observedAt: start.addingTimeInterval(seconds))
        }
        second.record(MinerInfo(raw: ["power": .number(30)]), observedAt: start.addingTimeInterval(65))
        let today = ObservedEnergy(histories: [first, second], now: start.addingTimeInterval(241), calendar: calendar)
        XCTAssertEqual(today.expected, 8)
        XCTAssertEqual(today.covered, 3)
        XCTAssertEqual(try XCTUnwrap(today.kWh), 0.001, accuracy: 1e-10)
        XCTAssertNil(ObservedEnergy(histories: [first], now: start, calendar: calendar).kWh)
    }
}
