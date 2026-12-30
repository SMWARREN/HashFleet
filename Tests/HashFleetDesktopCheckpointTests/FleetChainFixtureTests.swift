import Foundation
import HashFleetCore
import Testing
@testable import HashFleetDesktopCompatibility

#if os(macOS)
import AppKit
import AppKitBackend
#endif

@MainActor
struct FleetChainFixtureTests {
    @Test func originalDemoRowUsesTheFixtureRateDifficultyRewardAndPriceOffline() async throws {
        let resources = DesktopDemoResources()
        #expect(!resources.store.preferences.externalDataEnabled)
        let card = FleetChainCard(fleet: resources.store, insights: resources.insights)
        await resources.insights.refresh()
        let now = Date()
        let groups = ActiveMiningCoins.groups(devices: resources.store.devices, snapshots: resources.store.snapshots,
                                             now: now, isDemo: true)
        let btcGroup = try #require(groups.first { $0.coin == .btc })
        let row = card.chainRow(coin: .btc, group: btcGroup, now: now)
        #expect(row.miners == 3)
        #expect(row.rate == 3.02e12)
        #expect(row.difficulty == 140e12)
        #expect(row.height == 960_000)
        #expect(row.reward == 3.125)
        #expect(row.fresh && row.priceFresh)
        #expect(ChainObservation.blockValueUSD(reward: row.reward, priceUSD: row.usd, priceFresh: row.priceFresh) == 250_000)

        let windows = SoloOddsWindow.allCases.map {
            ChainObservation.oddsReading(hashrateHPS: row.rate, difficulty: row.difficulty,
                                         fresh: row.fresh, duration: $0.duration).fullLabel
        }
        #expect(Set(windows).count == SoloOddsWindow.allCases.count)
        let xec = card.chainRow(coin: .xec, group: nil, now: now)
        #expect(xec.usd == nil)
        #expect(!xec.priceFresh)
        #expect(xec.miners == 0 && xec.rate == row.rate)
    }

    @Test func unknownRatesAndPricesDoNotTurnIntoZero() {
        #expect(ChainObservation.oddsReading(hashrateHPS: nil, difficulty: 140e12, fresh: true,
                                            duration: SoloOddsWindow.day.duration).summary == "Needs fresh readings")
        let zero = ChainObservation.oddsReading(hashrateHPS: 0, difficulty: 140e12, fresh: true,
                                              duration: SoloOddsWindow.day.duration)
        #expect(zero.summary == "0.00%")
        #expect(zero.reciprocal == nil)
        #expect(ChainObservation.blockValueUSD(reward: nil, priceUSD: 80_000, priceFresh: true) == nil)
        #expect(ChainObservation.blockValueUSD(reward: 0, priceUSD: 80_000, priceFresh: true) == 0)
        #expect(ChainObservation.blockValueUSD(reward: 3.125, priceUSD: 80_000, priceFresh: false) == nil)
    }

    #if os(macOS)
    @Test func mountedCardUpdatesTheRealOddsAndKeepsStateAcrossResize() async throws {
        let resources = DesktopDemoResources()
        await resources.insights.refresh()
        let card = FleetChainCard(fleet: resources.store, insights: resources.insights, adaptiveSurface: true)
        let harness = DesktopCompatibilityHarness(view: card)
        harness.layout(width: 670, height: nil)
        let monthReading = try spokenBTC(in: harness.root)
        #expect(monthReading.contains("Full-time 30-day scenario"))
        #expect(monthReading.contains("1 in "))
        #expect(monthReading.contains("3.125 BTC"))
        #expect(view("dashboard.networkDetails", in: harness.root) == nil)

        try press("dashboard.soloOddsWindow.day", in: harness.root)
        harness.layout(width: 670, height: nil)
        let dayReading = try spokenBTC(in: harness.root)
        #expect(dayReading.contains("Full-time 1-day scenario"))
        #expect(dayReading.components(separatedBy: "Chance ").last != monthReading.components(separatedBy: "Chance ").last)
        #expect(view("dashboard.soloOddsWindow.day", in: harness.root)?.accessibilityValue() as? String == "Selected")

        harness.layout(width: 344, height: nil, textScale: 2)
        #expect(try spokenBTC(in: harness.root) == dayReading)
        #expect(views("dashboard.soloOddsWindow.day", in: harness.root).count == 1)
        try press("dashboard.soloOddsWindow.year", in: harness.root)
        harness.layout(width: 344, height: nil, textScale: 2)
        #expect(try spokenBTC(in: harness.root).contains("Full-time 1-year scenario"))
        #expect(!harness.window.isVisible)
    }

    @Test func originalNativeSheetsChangeOnlyCoinPreferencesAndDismiss() async throws {
        let resources = DesktopDemoResources()
        await resources.insights.refresh()
        let card = FleetChainCard(fleet: resources.store, insights: resources.insights, adaptiveSurface: true)
        let harness = DesktopCompatibilityHarness(view: card)
        harness.layout(width: 680, height: nil)
        try press("dashboard.soloOddsWindow.year", in: harness.root)
        harness.layout(width: 680, height: nil)

        try press("dashboard.soloAssumptions", in: harness.root)
        harness.layout(width: 680, height: nil)
        let assumptions = try #require(harness.sheetContent(containing: "soloAssumptions.sheet"))
        #expect(harness.sheetContent(containing: "coinSelection.sheet") == nil)
        #expect(text("soloAssumptions.period", in: assumptions) == "1-year scenario")
        #expect(text("soloAssumptions.demo", in: assumptions) == "Sample fleet readings and prices")
        #expect(text("soloAssumptions.chance", in: assumptions)?.contains("Each hash is independent") == true)
        #expect(text("soloAssumptions.hashrate", in: assumptions)?.contains("Pool rotation") == true)
        #expect(text("soloAssumptions.reward", in: assumptions)?.contains("excluding transaction fees") == true)
        assumptions.layoutSubtreeIfNeeded()
        let reward = try #require(view("soloAssumptions.reward", in: assumptions))
        let scroll = try #require(reward.enclosingScrollView)
        let document = try #require(scroll.documentView)
        #expect(document.bounds.height <= scroll.contentView.bounds.height + 1)
        #expect(scroll.contentView.bounds.contains(reward.convert(reward.bounds, to: scroll.contentView)))
        try press("soloAssumptions.done", in: assumptions)
        harness.layout(width: 680, height: nil)
        #expect(harness.sheetContent(containing: "soloAssumptions.sheet") == nil)

        try press("dashboard.coinSelection", in: harness.root)
        harness.layout(width: 680, height: nil)
        let options = try #require(harness.sheetContent(containing: "coinSelection.sheet"))
        #expect(harness.sheetContent(containing: "soloAssumptions.sheet") == nil)
        #expect(text("coinSelection.summary", in: options) == "1 coin shown")
        try changeSwitch("coinSelection.automatic", to: .off, in: options)
        harness.layout(width: 680, height: nil)
        #expect(resources.store.preferences.dashboardCoins == [.btc])
        try press("coinSelection.none", in: options)
        harness.layout(width: 680, height: nil)
        #expect(resources.store.preferences.dashboardCoins == [])
        #expect(text("coinSelection.summary", in: options) == "0 coins shown")
        #expect(text("dashboard.coinsEmpty", in: harness.root)?.hasPrefix("No coins selected.") == true)
        try changeSwitch("coinSelection.XEC", to: .on, in: options)
        harness.layout(width: 680, height: nil)
        #expect(resources.store.preferences.dashboardCoins == [.xec])
        #expect(view("dashboard.chain.XEC", in: harness.root) != nil)
        #expect(view("dashboard.chain.BTC", in: harness.root) == nil)
        try press("coinSelection.all", in: options)
        harness.layout(width: 680, height: nil)
        #expect(resources.store.preferences.dashboardCoins == Set(MiningPoolCoin.allCases))
        try changeSwitch("coinSelection.automatic", to: .on, in: options)
        harness.layout(width: 680, height: nil)
        #expect(resources.store.preferences.dashboardCoins == nil)
        #expect(view("dashboard.chain.BTC", in: harness.root) != nil)
        #expect(view("dashboard.chain.XEC", in: harness.root) == nil)
        try press("coinSelection.done", in: options)
        harness.layout(width: 680, height: nil)
        #expect(harness.sheetContent(containing: "coinSelection.sheet") == nil)
        #expect(try spokenBTC(in: harness.root).contains("Full-time 1-year scenario"))
        #expect(!resources.store.preferences.externalDataEnabled && resources.store.savedDevices.isEmpty)
        #expect(!harness.window.isVisible)
    }

    @Test func overviewActionsKeepDistinctHitTargetsAndSpeakSelectionWithoutCheckmarks() throws {
        let resources = DesktopDemoResources()
        resources.store.clearDemo()
        resources.insights.setDemo(false)
        var networkOpens = 0
        let card = FleetChainCard(fleet: resources.store, insights: resources.insights,
                                  adaptiveSurface: true, onOpenNetwork: { networkOpens += 1 })
        let harness = DesktopCompatibilityHarness(view: card)
        for (width, scale) in [(670.0, 1.0), (540.0, 1.75)] {
            harness.layout(width: width, height: nil, textScale: scale)
            var frames: [CGRect] = []
            for id in ["dashboard.coinSelection", "dashboard.networkDetails"] + SoloOddsWindow.allCases.map({ "dashboard.soloOddsWindow.\($0.rawValue)" }) {
                let button = try #require(view(id, in: harness.root) as? NSCustomButton)
                let frame = button.convert(button.bounds, to: harness.root)
                #expect(frame.width >= 44 && frame.height >= 28)
                #expect(harness.root.bounds.contains(frame))
                #expect(!frames.contains { $0.intersects(frame) })
                frames.append(frame)
            }
            for window in SoloOddsWindow.allCases {
                let id = "dashboard.soloOddsWindow.\(window.rawValue)"
                try press(id, in: harness.root)
                harness.layout(width: width, height: nil, textScale: scale)
                #expect(text(id, in: harness.root) == window.shortLabel)
                #expect(view(id, in: harness.root)?.accessibilityValue() as? String == "Selected")
            }
            try press("dashboard.networkDetails", in: harness.root)
        }
        #expect(networkOpens == 2)
        #expect(resources.insights.network == nil && !resources.insights.isLoading)
    }

    @Test func mountedNonDemoCardDoesNotLoadNetworkWhenPublicDataIsDisabled() throws {
        let resources = DesktopDemoResources()
        resources.store.clearDemo()
        resources.insights.setDemo(false)
        let harness = DesktopCompatibilityHarness(view: FleetChainCard(fleet: resources.store, insights: resources.insights))
        harness.layout(width: 540, height: nil)
        #expect(view("dashboard.chains", in: harness.root) != nil)
        #expect(view("dashboard.chain.BTC", in: harness.root) == nil)
        #expect(resources.insights.network == nil && !resources.insights.isLoading)
    }

    @Test func originalSheetActionsStayVisibleWhileLargeTextContentScrolls() async throws {
        let resources = DesktopDemoResources()
        await resources.insights.refresh()
        let card = FleetChainCard(fleet: resources.store, insights: resources.insights, adaptiveSurface: true)
        let harness = DesktopCompatibilityHarness(view: card)
        func layout() { harness.layout(width: 540, height: nil, textScale: 1.75) }
        layout()

        try press("dashboard.soloAssumptions", in: harness.root)
        layout()
        let assumptions = try #require(harness.sheetContent(containing: "soloAssumptions.sheet"))
        try assertFixedDone("soloAssumptions", bodyID: "soloAssumptions.reward", in: assumptions)
        try press("soloAssumptions.done", in: assumptions)
        layout()
        #expect(harness.sheetContent(containing: "soloAssumptions.sheet") == nil)

        try press("dashboard.coinSelection", in: harness.root)
        layout()
        let options = try #require(harness.sheetContent(containing: "coinSelection.sheet"))
        try changeSwitch("coinSelection.automatic", to: .off, in: options)
        layout()
        try assertFixedDone("coinSelection", bodyID: "coinSelection.XEC", in: options)
        try press("coinSelection.done", in: options)
        layout()
        #expect(harness.sheetContent(containing: "coinSelection.sheet") == nil)
    }

    private func assertFixedDone(_ sheetID: String, bodyID: String, in content: NSView) throws {
        content.layoutSubtreeIfNeeded()
        let done = try #require(view("\(sheetID).done", in: content))
        let body = try #require(view(bodyID, in: content))
        let scroll = try #require(body.enclosingScrollView)
        #expect(done.enclosingScrollView == nil)
        let before = done.convert(done.bounds, to: content)
        let viewport = scroll.convert(scroll.bounds, to: content)
        #expect(!before.isEmpty && content.bounds.contains(before))
        #expect(!before.intersects(viewport))
        let document = try #require(scroll.documentView)
        #expect(document.bounds.height > scroll.contentView.bounds.height)
        let initialOrigin = scroll.contentView.bounds.origin
        let end = CGPoint(x: initialOrigin.x, y: document.bounds.maxY - scroll.contentView.bounds.height)
        scroll.contentView.scroll(to: end)
        scroll.reflectScrolledClipView(scroll.contentView)
        #expect(scroll.contentView.bounds.origin != initialOrigin)
        #expect(done.convert(done.bounds, to: content) == before)
    }

    private func spokenBTC(in root: NSView) throws -> String {
        let node = try #require(view("dashboard.chain.BTC", in: root))
        return try #require(node.accessibilityLabel())
    }

    private func press(_ id: String, in root: NSView) throws {
        let button = try #require(view(id, in: root) as? NSCustomButton)
        #expect(button.accessibilityPerformPress())
    }

    private func changeSwitch(_ id: String, to state: NSControl.StateValue, in root: NSView) throws {
        let control = try #require(view(id, in: root) as? NSSwitch)
        #expect(control.accessibilityLabel()?.isEmpty == false)
        #expect(control.state != state)
        control.state = state
        let action = try #require(control.action)
        #expect(control.sendAction(action, to: control.target))
    }

    private func text(_ id: String, in root: NSView) -> String? {
        guard let identified = view(id, in: root) else { return nil }
        let values = textFields(in: identified)
        return values.count == 1 ? values[0] : nil
    }

    private func textFields(in view: NSView) -> [String] {
        guard !view.isHidden else { return [] }
        if let text = view as? NSTextField { return [text.stringValue] }
        return view.subviews.flatMap { textFields(in: $0) }
    }

    private func view(_ id: String, in root: NSView) -> NSView? { views(id, in: root).first }

    private func views(_ id: String, in root: NSView) -> [NSView] {
        guard !root.isHidden else { return [] }
        let match = root.accessibilityIdentifier() == id ? [root] : []
        return match + root.subviews.flatMap { views(id, in: $0) }
    }
    #endif
}
