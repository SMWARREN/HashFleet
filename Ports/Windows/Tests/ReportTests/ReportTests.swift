import XCTest
@testable import ReportCore

final class ReportTests: XCTestCase {
    func testMissingZeroAndSample() {
        XCTAssertEqual(ReportFixture.summary(MinerInfo(raw: [:])), "Hashrate: Not reported | Power: Not reported")
        XCTAssertTrue(ReportFixture.summary(MinerInfo(raw: ["power": .number(0)])).contains("Power: 0.0 W"))
        XCTAssertTrue(ReportFixture.summary(ReportFixture.sample).contains("19.2 W"))
    }
}
