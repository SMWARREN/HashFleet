import XCTest
@testable import ReportCore

final class SidebarTests: XCTestCase {
    func testMacTilesAndStatusColumn() {
        let tiles: [SidebarTile] = [.overview, .network, .energy, .achievements, .reports, .backup, .settings, .about, .support]
        XCTAssertEqual(SidebarTile.width, 20)
        XCTAssertEqual(tiles.map(\.rgb), [0xF5AC26, 0x2F7FE0, 0xE8B400, 0xF06E1E, 0x2AAE68, 0x1FA2B0, 0x7C868E, 0x5E5CE6, 0xE04F86])
        XCTAssertEqual(Set(tiles.map(\.glyph)).count, tiles.count)
        XCTAssertNil(FleetSidebarDestination.miner(.init()).iconStyle)
    }

    func testDemoSubtitleAndTrailingMetricsStayWithSelection() {
        let fleet = PreviewFleet()
        XCTAssertEqual(fleet.miners.map(\.sampleHost), ["gamma-demo.invalid", "office-demo.invalid", "supra-demo.invalid"])
        let rows = fleet.visible(search: "DEMO.INVALID", order: .temperature)
        XCTAssertEqual(rows.map(\.id), [3, 2, 1])
        let metrics = rows.map(SidebarReading.init(demo:))
        XCTAssertEqual(metrics.map(\.rate), ["638 GH/s", "1.16 TH/s", "1.22 TH/s"])
        XCTAssertEqual(metrics.map(\.temperature), ["59°C", "56°C", "53°C"])
        XCTAssertTrue(metrics.allSatisfy { $0.dot == SidebarTile.overview.rgb && $0.status == "Demo" })
        XCTAssertEqual(fleet.visible(search: "office-demo", order: .rate).map(\.id), [2])
    }

    func testMissingAndZeroAreNotInterchangeable() throws {
        let missing = SidebarReading(saved: nil)
        XCTAssertEqual(missing.status, "Not read")
        XCTAssertEqual(missing.rate, "–")
        XCTAssertEqual(missing.temperature, "–")
        let address = try RosterScope.loopbackFixture.baseURL("127.0.0.1:18388")
        let sample = #"{"boardVersion":"602","macAddr":"02:00:00:00:00:88","hashRate":0,"temp":0}"#
        let row = SidebarReading(saved: try LocalReading(Data(sample.utf8), baseURL: address, expected: nil))
        XCTAssertEqual(row.rate, "0 GH/s")
        XCTAssertEqual(row.temperature, "0°C")
        XCTAssertNotEqual(row.dot, missing.dot)
    }
}
