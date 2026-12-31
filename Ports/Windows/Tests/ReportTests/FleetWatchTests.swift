import Foundation
import HashFleetCore
import XCTest
@testable import ReportCore

final class FleetWatchTests: XCTestCase {
    func testEdgesNotLevels() throws {
        var watch = FleetWatch()
        let id = UUID()
        XCTAssertNil(FleetWatch.Limits(celsius: 0, watts: 5))
        XCTAssertNil(FleetWatch.Limits(celsius: 50, watts: -1))
        watch.limits = FleetWatch.Limits(celsius: 60, watts: 20)
        let hot = MinerInfo(raw: ["temp": .number(60), "power": .number(21), "hashRate": .integer(0), "bestDiff": .integer(1)])
        let resumed = MinerInfo(raw: ["temp": .integer(50), "power": .number(0), "hashRate": .number(300), "bestDiff": .integer(2)])
        func read(_ info: MinerInfo?, _ seconds: Double) {
            watch.record(id, info: info, at: Date(timeIntervalSince1970: seconds))
        }
        read(hot, 1)
        read(hot, 2)
        read(MinerInfo(raw: [:]), 3)
        read(resumed, 2)
        XCTAssertEqual(watch.events.map(\.kind), [.first, .hot, .highPower, .stopped])
        read(nil, 4)
        read(nil, 5)
        read(resumed, 6)
        XCTAssertEqual(watch.events.prefix(6).map(\.kind), [.returned, .cool, .normalPower, .hashing, .best, .unavailable])
        for index in 7...210 { read(index.isMultiple(of: 2) ? hot : nil, Double(index)) }
        XCTAssertEqual(watch.events.count, 128)
        watch.forget(id)
        XCTAssertTrue(watch.events.isEmpty)
    }

    func testBatchKeepsEachIdentityEvenOnFailure() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("batch.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        var roster = try LocalRoster(file: url, scope: .privateLAN)
        for index in 1...9 {
            let base = try roster.scope.baseURL("10.5.7.\(index)")
            let bytes = Data("""
            {"boardVersion":"602","macAddr":"02:11:22:33:44:0\(index)","hashRate":0}
            """.utf8)
            let info = try LocalReading(bytes, baseURL: base, expected: nil)
            _ = try roster.add(info, name: "Miner \(index)")
        }
        let results = await RosterRefresh.collect(roster.entries) { _ in nil }
        XCTAssertEqual(results.count, 9)
        XCTAssertEqual(Set(results.map(\.id)), Set(roster.entries.map(\.id)))
        XCTAssertTrue(results.allSatisfy { $0.reading == nil })
    }
}
