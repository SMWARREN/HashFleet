import Foundation
import XCTest
@testable import HashFleetCore

final class FleetNetworkDiscoveryTests: XCTestCase {
    func testScanPlanIsBoundedAndSkipsLocalAddress() {
        let plan = FleetDiscoveryScanPlan.plan(forIPv4Address: "192.168.1.42")

        XCTAssertEqual(plan?.localAddress, "192.168.1.42")
        XCTAssertEqual(plan?.hosts.count, 253)
        XCTAssertEqual(plan?.hosts.first, "192.168.1.1")
        XCTAssertEqual(plan?.hosts.last, "192.168.1.254")
        XCTAssertFalse(plan?.hosts.contains("192.168.1.42") == true)
    }

    func testScanPlanRejectsPublicAndMalformedAddresses() {
        for address in ["8.8.8.8", "172.15.0.4", "172.32.0.4", "192.0.2.7", "not-an-ip", "192.168.1.999", "127.0.0.1"] {
            XCTAssertNil(FleetDiscoveryScanPlan.plan(forIPv4Address: address), address)
        }
    }

    func testLANPlanRespectsSmallerSubnetAndExcludesAllLocalAliases() throws {
        let plan = try XCTUnwrap(FleetDiscoveryScanPlan.unambiguousPlan(for: [
            interface("192.168.1.66", prefix: 26),
            interface("192.168.1.69", prefix: 26),
            interface("192.168.1.70", prefix: 26, index: 2, eligible: false)
        ]))
        XCTAssertEqual(plan.localAddress, "192.168.1.66")
        XCTAssertEqual(plan.hosts.first, "192.168.1.65")
        XCTAssertEqual(plan.hosts.last, "192.168.1.126")
        XCTAssertEqual(plan.hosts.count, 59)
        XCTAssertTrue(Set(plan.hosts).isDisjoint(with: ["192.168.1.66", "192.168.1.69", "192.168.1.70"]))
    }

    func testLANPlanCapsBroaderNetworksAndHandlesPointToPointBoundaries() {
        let plan = FleetDiscoveryScanPlan.unambiguousPlan(for: [interface("10.1.2.42", prefix: 16)])
        XCTAssertEqual(plan?.hosts.count, 253)
        XCTAssertEqual(plan?.hosts.first, "10.1.2.1")
        XCTAssertEqual(plan?.hosts.last, "10.1.2.254")
        XCTAssertEqual(FleetDiscoveryScanPlan.unambiguousPlan(for: [interface("172.18.5.253", prefix: 30)])?.hosts,
                       ["172.18.5.254"])
        for prefix in [0, 31, 32, 255] {
            XCTAssertNil(FleetDiscoveryScanPlan.unambiguousPlan(for: [interface("10.1.2.42", prefix: prefix)]))
        }
        XCTAssertNil(FleetDiscoveryScanPlan.unambiguousPlan(for: [interface("10.1.2.64", prefix: 26)]))
        XCTAssertNil(FleetDiscoveryScanPlan.unambiguousPlan(for: [interface("10.1.2.127", prefix: 26)]))
    }

    func testLANPlanDoesNotGuessBetweenMultipleNetworksOrUseIneligibleInterfaces() {
        let active = interface("192.168.40.10")
        XCTAssertNil(FleetDiscoveryScanPlan.unambiguousPlan(for: [active, interface("192.168.40.11", index: 2)]))
        XCTAssertNil(FleetDiscoveryScanPlan.unambiguousPlan(for: [active, interface("192.168.41.10")]))
        XCTAssertNil(FleetDiscoveryScanPlan.unambiguousPlan(for: [
            interface("192.168.40.10", eligible: false), interface("127.0.0.1"), interface("192.0.2.10")
        ]))
        XCTAssertEqual(FleetDiscoveryScanPlan.unambiguousPlan(for: [
            active, interface("192.168.41.10", index: 2, eligible: false)
        ])?.localAddress, active.address)
    }

    func testLabRelayCanOnlyProbeLoopbackOrOnePeerOnTheSelectedPrivateNetwork() throws {
        let local = try XCTUnwrap(FleetDiscoveryScanPlan.unambiguousPlan(for: [interface("192.168.45.3")]))
        let bridge = try XCTUnwrap(FleetDiscoveryScanPlan.labRelay(host: "192.168.45.1", ports: 18381...18394, localPlan: local))
        XCTAssertTrue(bridge.isLabRelay)
        XCTAssertEqual(bridge.localAddress, local.localAddress)
        XCTAssertEqual(bridge.hosts, (18381...18394).map { "192.168.45.1:\($0)" })
        XCTAssertFalse(local.isLabRelay)
        for host in ["192.168.45.0", "192.168.45.255", "192.168.45.3", "192.168.46.1", "8.8.8.8", "localhost", "127.0.0.2"] {
            XCTAssertNil(FleetDiscoveryScanPlan.labRelay(host: host, ports: 18381...18394, localPlan: local), host)
        }
        XCTAssertNil(FleetDiscoveryScanPlan.labRelay(host: "192.168.45.1", ports: 18381...18394, localPlan: nil))
        let loopback = try XCTUnwrap(FleetDiscoveryScanPlan.labRelay(host: "127.0.0.1", ports: 65_520...65_535, localPlan: nil))
        XCTAssertEqual(loopback.hosts.count, 16)
        XCTAssertEqual(loopback.hosts.last, "127.0.0.1:65535")
        for range in [80...80, 65535...65536, 65519...65535, Int.min...Int.max] {
            XCTAssertNil(FleetDiscoveryScanPlan.labRelay(host: "127.0.0.1", ports: range, localPlan: nil))
        }
    }

    #if os(Windows)
    func testProxyEnvironmentPreventsUnsolicitedWindowsDiscovery() {
        XCTAssertFalse(PlatformHTTP.allowsDirectDiscovery(in: ["HtTp_PrOxY": "http://127.0.0.1:1"]))
        XCTAssertFalse(PlatformHTTP.allowsDirectDiscovery(in: ["ALL_PROXY": "socks5://127.0.0.1:1", "NO_PROXY": "*"]))
        XCTAssertTrue(PlatformHTTP.allowsDirectDiscovery(in: ["HTTP_PROXY": "", "HTTPS_PROXY": "http://127.0.0.1:1"]))
    }
    #endif

    private func interface(_ address: String, prefix: Int = 24, index: UInt32 = 1, eligible: Bool = true)
        -> DiscoveryInterfaceAddress {
        DiscoveryInterfaceAddress(address: address, prefixLength: prefix, interfaceIndex: index, isEligible: eligible)
    }

    func testValidSystemInfoBecomesAReadOnlyCandidate() throws {
        let body = Data(#"{"hostname":"Desk Gamma","ASICModel":"BM1370","hashRate":1220,"power":19}"#.utf8)
        let candidate = FleetNetworkDiscovery.candidate(
            host: "192.168.1.17",
            statusCode: 200,
            contentType: "application/json",
            body: body
        )

        XCTAssertEqual(candidate?.name, "Desk Gamma")
        XCTAssertEqual(candidate?.model, "BM1370")
        XCTAssertEqual(candidate?.address, "192.168.1.17")
        XCTAssertEqual(candidate?.device.kind, .espMiner)
        XCTAssertEqual(candidate?.info.hashRate, 1220)
    }

    func testCaptivePortalAndUnknownResponsesAreExcluded() {
        let html = Data("<html>sign in</html>".utf8)
        XCTAssertNil(FleetNetworkDiscovery.candidate(
            host: "192.168.1.17", statusCode: 200, contentType: "text/html", body: html
        ))

        let unknown = Data(#"{"message":"hello"}"#.utf8)
        XCTAssertNil(FleetNetworkDiscovery.candidate(
            host: "192.168.1.18", statusCode: 200, contentType: "application/json", body: unknown
        ))
        XCTAssertNil(FleetNetworkDiscovery.candidate(
            host: "192.168.1.19", statusCode: 503, contentType: "application/json", body: unknown
        ))
    }

    func testCandidatesSortByNumericAddressThenName() {
        let info = MinerInfo(raw: ["hashRate": .number(1)])
        let candidates = [
            FleetDiscoveryCandidate(address: "192.168.1.10", name: "m", info: info),
            FleetDiscoveryCandidate(address: "192.168.1.2", name: "m", info: info),
            FleetDiscoveryCandidate(address: "192.168.1.9", name: "m", info: info)
        ]

        XCTAssertEqual(
            FleetNetworkDiscovery.sorted(candidates).map(\.address),
            ["192.168.1.2", "192.168.1.9", "192.168.1.10"]
        )
    }

    func testEmptyScanReturnsNoCandidatesWithoutInventingDevices() async {
        let plan = FleetDiscoveryScanPlan(localAddress: "192.168.1.42", hosts: [])
        let candidates = await FleetNetworkDiscovery.scan(plan: plan)

        XCTAssertTrue(candidates.isEmpty)
    }
}
