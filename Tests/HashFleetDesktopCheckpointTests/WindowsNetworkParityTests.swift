import Foundation
import Testing
import HashFleetCore
@testable import HashFleetDesktopCompatibility

/// Exercises the original Network Insights view and store with deterministic demo snapshots.
/// The demo path short-circuits every public-data client, so the test cannot contact a provider.
@Suite("Windows Network shared source parity")
@MainActor
struct WindowsNetworkParityTests {
    @Test func demoPolicyAndNetworkResultsStayOffline() async throws {
        let insights = MiningInsightsStore()
        insights.setDemo(true)
        await insights.refresh()

        #expect(!FleetChainDataPolicy.canDisplay(isDemo: false, externalDataEnabled: false))
        #expect(FleetChainDataPolicy.canDisplay(isDemo: true, externalDataEnabled: false))
        #expect(insights.network?.mining.value != nil)
        #expect(insights.poolNetworks.count == MiningPoolCoin.soloFuryCoins.count)
        #expect(insights.isDemo)
    }

    @Test func originalSoloOutcomeScopesUseSyntheticFleetSnapshots() throws {
        let suiteName = "WindowsNetworkParityTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let fleet = FleetStore(defaults: defaults)
        fleet.isDemo = true
        fleet.devices = DemoFleet.devices
        fleet.snapshots = DemoFleet.snapshots(for: fleet.devices)

        let insights = MiningInsightsStore()
        insights.setDemo(true)
        let page = NetworkInsightsView(fleet: fleet, insights: insights)
        let scopes = page.soloOutcomeScopes(now: Date())

        #expect(scopes.contains { $0.id == "fleet" })
        #expect(scopes.contains { $0.hashrateHPS > 0 })
    }
}
