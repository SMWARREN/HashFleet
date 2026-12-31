import Foundation
import HashFleetCore
import XCTest
@testable import ReportCore

final class DetailPresentationTests: XCTestCase {
    private let observed = Date(timeIntervalSince1970: 1_800_000_000)

    func testDemoMinerKeepsReportedNumbersAndOmitsSecrets() throws {
        let miner = try XCTUnwrap(PreviewFleet().miners.first)
        let detail = DetailPresentation(info: miner.info, observed: miner.info.raw.isEmpty ? nil : PreviewFleet().capturedAt)
        XCTAssertEqual(detail.conditions.first { $0.id == "temp" }?.unit, "°C")
        XCTAssertEqual(detail.conditions.first { $0.id == "power" }?.unit, "W")
        XCTAssertEqual(detail.conditions.first { $0.id == "fan1" }?.unit, "RPM")
        XCTAssertNotNil(detail.conditions.first { $0.id == "efficiency" })
        XCTAssertFalse(detail.shares.isEmpty)
        XCTAssertFalse(detail.pool.host.contains("@"))
        XCTAssertFalse(detail.pool.host.localizedCaseInsensitiveContains("password"))
        let encoded = String(describing: detail)
        XCTAssertFalse(encoded.localizedCaseInsensitiveContains("stratumuser"))
        XCTAssertFalse(encoded.localizedCaseInsensitiveContains("ssid"))
    }

    func testMissingFieldsStayMissingWhileExplicitZeroRemains() {
        let empty = DetailPresentation(info: MinerInfo(raw: [:]), observed: nil)
        XCTAssertTrue(empty.conditions.isEmpty)
        XCTAssertNil(empty.trend)
        XCTAssertTrue(empty.shares.isEmpty)
        XCTAssertEqual(empty.activity, "No recorded mining activity.")
        XCTAssertEqual(empty.pool.host, "Not reported")
        XCTAssertEqual(empty.pool.difficulty, "Not reported")

        let zero = MinerInfo(raw: [
            "temp": .number(0), "power": .number(0), "fanrpm": .number(0), "fanspeed": .number(0),
            "hashRate": .number(0), "sharesAccepted": .integer(0), "sharesRejected": .integer(0)
        ])
        let shown = DetailPresentation(info: zero, observed: observed)
        XCTAssertEqual(shown.conditions.map(\.id), ["temp", "power", "fan", "fan1"])
        XCTAssertEqual(shown.conditions.first { $0.id == "fan1" }?.value, "0 RPM (or stopped)")
        XCTAssertNil(shown.conditions.first { $0.id == "efficiency" })
        XCTAssertEqual(shown.shares.map(\.value), ["0", "0", "No shares yet"])
        XCTAssertNil(shown.trend)
    }

    func testSentinelTemperatureAndCredentialsAreNotPresented() {
        let info = MinerInfo(raw: [
            "temp": .number(-1),
            "power": .number(12),
            "hashRate": .number(500),
            "isUsingFallbackStratum": .bool(true),
            "fallbackStratumURL": .string("stratum+tcp://worker:secret@backup.example:3333"),
            "sharesRejectedReasons": .array([.string("stale")])
        ])
        let detail = DetailPresentation(info: info, observed: observed)
        XCTAssertNil(detail.conditions.first { $0.id == "temp" })
        XCTAssertEqual(detail.conditions.first { $0.id == "efficiency" }?.number, "24.0")
        XCTAssertEqual(detail.pool.host, "Not reported")
        XCTAssertEqual(detail.pool.title, "Configured pool")
        XCTAssertFalse(detail.pool.host.contains("secret"))
        XCTAssertFalse(detail.pool.host.contains("worker"))
        XCTAssertEqual(detail.pool.usingFallback, true)
    }

    func testRecordedSeriesKeepsGapsAndDoesNotInventPoints() throws {
        let points = [
            HashratePoint(date: observed.addingTimeInterval(-600), value: 100),
            HashratePoint(date: observed.addingTimeInterval(-120), value: 0),
            HashratePoint(date: observed.addingTimeInterval(-60), value: 140)
        ]
        let info = MinerInfo(raw: ["hashRate_1m": .number(140), "hashRate_1h": .number(100)])
        let detail = DetailPresentation(info: info, observed: observed, history: points)
        let trend = try XCTUnwrap(detail.trend)
        XCTAssertEqual(trend.count, 3)
        XCTAssertEqual(trend.lines.map(\.count), [1, 2])
        XCTAssertEqual(trend.comparison, "Rising (1-minute average above 1-hour average)")
        XCTAssertEqual(trend.low, "0 GH/s")
        XCTAssertTrue(trend.lines.flatMap { $0 }.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
        XCTAssertEqual(detail.hours.count, 24)
        XCTAssertTrue(detail.activity.hasPrefix("Hashing "))
        XCTAssertGreaterThan(detail.hours.filter { $0.average == nil }.count, 0)
    }

    func testInvalidHistoryNeverBecomesALine() {
        let bad = [
            HashratePoint(date: observed.addingTimeInterval(-30), value: .nan),
            HashratePoint(date: observed.addingTimeInterval(-20), value: -5),
            HashratePoint(date: observed.addingTimeInterval(20), value: 80)
        ]
        let detail = DetailPresentation(info: MinerInfo(raw: [:]), observed: observed, history: bad)
        XCTAssertNil(detail.trend)
        XCTAssertEqual(detail.activity, "Hashing 1 of last 24 hours")
        XCTAssertEqual(detail.hours.filter { $0.average != nil }.count, 1)
    }
}
