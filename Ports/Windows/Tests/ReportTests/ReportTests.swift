import XCTest
@testable import ReportCore

final class ReportTests: XCTestCase {
    func testWorkshopDiagnostics() {
        let model = MinerDiagnosticsModel(info: ReportFixture.sample)
        XCTAssertEqual(model.electrical.configuredFrequencyMHz, 575)
        XCTAssertNil(model.electrical.actualFrequencyMHz)
        XCTAssertEqual(model.thermal.targetTempCelsius, 55)
        XCTAssertEqual(model.hashrate.sharesRejected, 3)
        XCTAssertTrue(model.attentionNotes.contains { $0.contains("rejected 3") })
    }

    func testMissingZeroAndSample() {
        XCTAssertEqual(ReportFixture.summary(MinerInfo(raw: [:])), "Hashrate: Not reported | Power: Not reported")
        XCTAssertTrue(ReportFixture.summary(MinerInfo(raw: ["power": .number(0)])).contains("Power: 0.0 W"))
        XCTAssertTrue(ReportFixture.summary(ReportFixture.sample).contains("19.2 W"))
    }
}
