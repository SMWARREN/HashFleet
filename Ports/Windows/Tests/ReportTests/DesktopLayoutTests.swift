import XCTest
@testable import ReportCore

final class DesktopLayoutTests: XCTestCase {
    func testSidebarKeepsSpaceForContent() {
        XCTAssertNil(DesktopLayout.sidebar(width: .nan))
        XCTAssertNil(DesktopLayout.sidebar(width: 599))
        XCTAssertEqual(DesktopLayout.sidebar(width: 600), 260)
        XCTAssertEqual(DesktopLayout.sidebar(width: 720), 280)
        XCTAssertEqual(DesktopLayout.sidebar(width: 1600), 300)
    }

    func testPinnedMacBreakpointsForTheActualContentPane() {
        for (width, dashboard, detail) in [(699, 1, 1), (700, 2, 1), (760, 2, 2), (1079, 2, 2), (1080, 3, 2), (1180, 3, 3)] {
            XCTAssertEqual(DesktopLayout.columns(width: Double(width)), dashboard)
            XCTAssertEqual(DesktopLayout.columns(width: Double(width), detail: true), detail)
        }
        XCTAssertEqual(DesktopLayout.columns(width: 1800, preferred: 2), 2)
        XCTAssertEqual(DesktopLayout.columns(width: 1800, largeText: true), 1)
        XCTAssertEqual(DesktopLayout.columns(width: .infinity), 1)
    }
}
