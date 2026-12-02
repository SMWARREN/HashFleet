import HashFleetCore
import os
import Testing
@testable import hashfleet

struct StatusDiscoveryProgressTests {
    @Test func announcesDiscoveryBeforeScanningAndReportsProgress() async {
        let plan = FleetDiscoveryScanPlan(localAddress: "192.0.2.1", hosts: ["192.0.2.2", "192.0.2.3"])
        let notices = OSAllocatedUnfairLock(initialState: [String]())
        let candidate = FleetDiscoveryCandidate(
            address: plan.hosts[0], name: "Fixture Miner", info: MinerInfo(raw: ["hashRate": .number(1)])
        )
        let snapshot = await HashFleetCLI.discoverFleet(
            progress: { message in notices.withLock { $0.append(message) } }, plan: plan,
            scan: { suppliedPlan, update in
                #expect(suppliedPlan == plan)
                #expect(notices.withLock { $0 } == ["Scanning the local network for miners (2 addresses)..."])
                update([], 1)
                #expect(notices.withLock { $0.last } == "Scan progress: 1/2 addresses checked.")
                update([candidate], 2)
                return [candidate]
            }
        )

        #expect(notices.withLock { $0 } == [
            "Scanning the local network for miners (2 addresses)...",
            "Scan progress: 1/2 addresses checked.",
            "Scan complete: 1 miner found."
        ])
        #expect(snapshot.miners.map(\.address) == [candidate.address])
    }

    @Test func distinguishesUnavailableNetworkFromACompletedEmptyScan() async {
        let notices = OSAllocatedUnfairLock(initialState: [String]())
        let progress: HashFleetCLI.ScanProgress = { message in notices.withLock { $0.append(message) } }
        let unavailable = await HashFleetCLI.discoverFleet(progress: progress, plan: nil) { _, _ in
            Issue.record("No scan should run without a local plan")
            return []
        }
        #expect(unavailable.miners.isEmpty)
        #expect(notices.withLock { $0 } == ["Local discovery skipped: no eligible IPv4 addresses to scan."])

        notices.withLock { $0.removeAll() }
        let plan = FleetDiscoveryScanPlan(localAddress: "192.0.2.1", hosts: ["192.0.2.2", "192.0.2.3"])
        let empty = await HashFleetCLI.discoverFleet(progress: progress, plan: plan) { _, update in
            update([], plan.hosts.count)
            return []
        }
        #expect(empty.miners.isEmpty)
        #expect(notices.withLock { $0 } == [
            "Scanning the local network for miners (2 addresses)...", "Scan complete: 0 miners found."
        ])
    }
}
