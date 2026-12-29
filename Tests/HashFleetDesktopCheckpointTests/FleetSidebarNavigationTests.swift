import Foundation
import HashFleetCore
import Testing
#if SWIFT_PACKAGE
@testable import HashFleetDesktopCompatibility
#else
@testable import HashFleetMac
#endif

@Suite("Shared production sidebar navigation")
struct FleetSidebarNavigationTests {
    @Test func filtersTheOriginalDemoFleetWithoutReorderingIt() throws {
        let devices = DemoFleet.devices
        let device = try #require(devices.first)
        #expect(FleetSidebarNavigation.filteredDevices(devices, matching: FleetSidebarNavigation.query(from: " \n")) == devices)
        let query = FleetSidebarNavigation.query(from: " \(device.name.uppercased())\n")
        #expect(FleetSidebarNavigation.filteredDevices(devices, matching: query) == [device])
        #expect(FleetSidebarNavigation.filteredDevices(devices, matching: device.address) == [device])
        #expect(FleetSidebarNavigation.filteredDevices(devices, matching: "no matching miner").isEmpty)
    }

    @Test func focusOrderUsesOnlyFilteredMinersAndKeepsEachRouteUnique() throws {
        let devices = DemoFleet.devices
        let device = try #require(devices.last)
        let visible = FleetSidebarNavigation.filteredDevices(devices, matching: device.address)
        #expect(visible == [device])
        for essentials in [false, true] {
            for moreTools in [false, true] {
                let order = FleetSidebarNavigation.focusOrder(
                    filteredDevices: visible.map(\.id), isEssentials: essentials, showsMoreTools: moreTools
                )
                let tools: [FleetSidebarDestination] = [.network, .energy, .achievements, .reports, .backup]
                let expected: [FleetSidebarDestination] = [.overview, .miner(device.id)]
                    + (essentials ? [.monitoring] : [])
                    + (essentials && !moreTools ? [] : tools + (essentials ? [] : [.monitoring]) + [.about, .support])
                #expect(order == expected)
                #expect(Set(order.map(\.id)).count == order.count)
                #expect(order.dropFirst().first?.id == "miner-\(device.id.uuidString)")
            }
        }
    }

    @Test func arrowMovementDoesNotWrapOrFocusAFilteredOutRow() throws {
        let miner = try #require(DemoFleet.devices.first?.id)
        let order: [FleetSidebarDestination] = [.overview, .monitoring]
        #expect(FleetSidebarNavigation.adjacentDestination(in: order, from: .overview, movingDown: false) == .overview)
        #expect(FleetSidebarNavigation.adjacentDestination(in: order, from: .overview, movingDown: true) == .monitoring)
        #expect(FleetSidebarNavigation.adjacentDestination(in: order, from: .monitoring, movingDown: true) == .monitoring)
        #expect(FleetSidebarNavigation.adjacentDestination(in: order, from: .monitoring, movingDown: false) == .overview)
        #expect(FleetSidebarNavigation.adjacentDestination(in: order, from: .miner(miner), movingDown: true) == nil)
        #expect(FleetSidebarNavigation.adjacentDestination(in: [], from: .overview, movingDown: false) == nil)
    }
}
