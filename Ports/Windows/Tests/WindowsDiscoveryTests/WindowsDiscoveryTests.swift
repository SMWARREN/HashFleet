import XCTest
import WindowsDiscovery

final class WindowsDiscoveryTests: XCTestCase {
    func testPlansOnePrivate24AndExcludesEveryLocalAlias() throws {
        let plan = try XCTUnwrap(WindowsDiscovery.plan(for: [
            .init(address: "192.168.50.10", prefixLength: 24, interfaceIndex: 7, isEligible: true),
            .init(address: "192.168.50.11", prefixLength: 24, interfaceIndex: 7, isEligible: true)
        ]))

        XCTAssertEqual(plan.localAddress, "192.168.50.10")
        XCTAssertEqual(plan.interfaceIndex, 7)
        XCTAssertEqual(plan.hosts.count, 252)
        XCTAssertFalse(plan.hosts.contains("192.168.50.10"))
        XCTAssertFalse(plan.hosts.contains("192.168.50.11"))
        XCTAssertEqual(plan.hosts.first, "192.168.50.1")
        XCTAssertEqual(plan.hosts.last, "192.168.50.254")
    }

    func testHonorsNarrowSubnetNetworkAndBroadcast() throws {
        let plan = try XCTUnwrap(WindowsDiscovery.plan(for: [
            .init(address: "10.4.8.130", prefixLength: 25, interfaceIndex: 2, isEligible: true)
        ]))

        XCTAssertEqual(plan.hosts.count, 125)
        XCTAssertEqual(plan.hosts.first, "10.4.8.129")
        XCTAssertEqual(plan.hosts.last, "10.4.8.254")
        XCTAssertFalse(plan.hosts.contains("10.4.8.127"))
        XCTAssertFalse(plan.hosts.contains("10.4.8.130"))
    }

    func testRejectsAmbiguousEligibleAdapters() {
        let addresses = [
            DiscoveryInterfaceAddress(address: "192.168.1.10", prefixLength: 24, interfaceIndex: 1, isEligible: true),
            DiscoveryInterfaceAddress(address: "192.168.2.10", prefixLength: 24, interfaceIndex: 2, isEligible: true)
        ]
        XCTAssertNil(WindowsDiscovery.plan(for: addresses))
    }

    func testIgnoresIneligibleAndPublicAddresses() throws {
        let plan = try XCTUnwrap(WindowsDiscovery.plan(for: [
            .init(address: "203.0.113.20", prefixLength: 24, interfaceIndex: 1, isEligible: true),
            .init(address: "192.168.9.20", prefixLength: 24, interfaceIndex: 2, isEligible: false),
            .init(address: "192.168.9.21", prefixLength: 24, interfaceIndex: 3, isEligible: true)
        ]))
        XCTAssertEqual(plan.localAddress, "192.168.9.21")
        XCTAssertEqual(plan.interfaceIndex, 3)
    }

    func testRejectsMalformedOrBoundaryAddresses() {
        for address in ["192.168.1", "192.168.1.01", "192.168.1.256", "192.168.1.0", "192.168.1.255"] {
            XCTAssertNil(WindowsDiscovery.plan(for: [
                .init(address: address, prefixLength: 24, interfaceIndex: 1, isEligible: true)
            ]), "Expected \(address) to be rejected")
        }
    }

    func testRejectsUnsupportedPrefixLengths() {
        for prefix in [0, 31, 32, 33] {
            XCTAssertNil(WindowsDiscovery.plan(for: [
                .init(address: "10.0.0.10", prefixLength: prefix, interfaceIndex: 1, isEligible: true)
            ]), "Expected /\(prefix) to be rejected")
        }
    }

    func testPlansSingleHostWindowForNarrowPrefixWithoutProbing() throws {
        let plan = try XCTUnwrap(WindowsDiscovery.plan(for: [
            .init(address: "172.20.0.2", prefixLength: 30, interfaceIndex: 4, isEligible: true)
        ]))
        XCTAssertEqual(plan.hosts, ["172.20.0.1"])
    }
}
