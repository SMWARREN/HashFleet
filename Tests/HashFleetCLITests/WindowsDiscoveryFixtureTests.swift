#if os(Windows)
import Foundation
import HashFleetCore
import Testing
@testable import hashfleet

// The PowerShell harness supplies local fixture ports, not paths or network addresses.
private let fixturePorts = ProcessInfo.processInfo.environment["HASHFLEET_WINDOWS_DISCOVERY_PORTS"]

@Test(.enabled(if: fixturePorts != nil, "Run Scripts/test-windows-cli.ps1 with -DiscoveryTests."))
func windowsLoopbackDiscovery() async throws {
    // Exercise the native first-run planner without sending a packet to the selected subnet.
    let native = try #require(try HashFleetCLI.automaticDiscoveryPlan())
    #expect((1...253).contains(native.hosts.count))
    #expect(!native.hosts.contains(native.localAddress))

    let ports = try #require(fixturePorts).split(separator: ",").compactMap { UInt16($0) }
    try #require(ports.count == 2 && Set(ports).count == 2 && ports.allSatisfy { $0 > 0 })
    let hosts = ports.map { "127.0.0.1:\($0)" }
    let plan = FleetDiscoveryScanPlan(localAddress: "127.0.0.2", hosts: hosts)
    // Use the real Windows HTTP stack with the CLI entry point shared by status and watch.
    let snapshot = await HashFleetCLI.discoverFleet(useFlatFirmwarePayload: true, plan: plan)
    #expect(snapshot.miners.map(\.address) == [hosts[0]])
    #expect(snapshot.miners.first?.name == "bitaxe-fixture")
    #expect(snapshot.miners.first?.info?.raw["hashRate"]?.stringValue == "1420.5")
}
#endif
