#if HASHFLEET_DESKTOP_ADAPTER
@_spi(Backends) import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

struct FleetChainCard: View {
    let fleet: FleetStore
    let insights: MiningInsightsStore
    var compact: Bool = false
    var compactPreview: Bool = false
    var adaptiveSurface = false
    @Environment(\.scenePhase) private var scenePhase
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.window) private var window
    @Environment(\.desktopTextScale) private var textScale
    @State private var clock = Date()
    @State private var presentedSheet: DesktopSheet?
    var onOpenNetwork: (@MainActor @Sendable () -> Void)?

    private enum DesktopSheet { case coins, assumptions }
    #else
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showingAssumptions = false
    @State private var previewDestination: PreviewDestination?

    private enum PreviewDestination: Hashable { case coins, network }
    #endif
    @State private var selectedOddsWindow: SoloOddsWindow = .month

    private var cardInk: Color { compactPreview || adaptiveSurface ? FleetTheme.ink : FleetTheme.panelInk }
    private var cardSecondary: Color { compactPreview || adaptiveSurface ? FleetTheme.secondary : FleetTheme.panelSecondary }
    private var cardAccent: Color { adaptiveSurface ? FleetTheme.accent : FleetTheme.panelAccent }

    private var canLoad: Bool {
        FleetChainDataPolicy.canDisplay(isDemo: fleet.isDemo,
                                       externalDataEnabled: fleet.preferences.externalDataEnabled)
            && !fleet.devices.isEmpty && (fleet.isDemo || fleet.onlineCount > 0)
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        composition(now: clock)
            .sheet(isPresented: Binding(get: { presentedSheet != nil }, set: { if !$0 { presentedSheet = nil } })) {
                switch presentedSheet {
                case .coins: coinSelectionPage(now: clock)
                case .assumptions: assumptionsSheet
                case nil: EmptyView()
                }
            }
            .task(id: loadIdentity) { await refresh(loadIdentity) }
        #else
        TimelineView(.periodic(from: .now, by: 60)) { timeline in
            composition(now: timeline.date)
        }
        .navigationDestination(item: $previewDestination) { destination in
            switch destination {
            case .coins: coinSelectionPage(now: .now)
            case .network: networkPage
            }
        }
        .sheet(isPresented: $showingAssumptions) { assumptionsSheet }
        .task(id: loadIdentity) { await refresh(loadIdentity) }
        #endif
    }

    private func composition(now: Date) -> some View {
        VStack(alignment: .leading, spacing: compactPreview ? 2 : 6) {
            if compactPreview {
                previewHeader
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    standardHeader(now: now)
                    oddsWindowHeader
                }
            }
            coinRows(now: now)
        }
        .fleetOverviewInk(cardInk)
        .padding(.horizontal, compactPreview ? 10 : 0)
        .padding(.bottom, compactPreview ? 9 : 0)
        .fleetCard(
            padding: compactPreview ? 0 : (adaptiveSurface ? 16 : (compact ? 10 : 14)),
            fill: compactPreview || adaptiveSurface ? FleetTheme.surface : FleetTheme.soloSurface,
            border: adaptiveSurface ? FleetTheme.separator : (compactPreview ? .clear : FleetTheme.comparisonBorder.opacity(0.25)),
            borderWidth: adaptiveSurface ? 1 : 0.5,
            cornerRadius: adaptiveSurface ? 20 : (compactPreview ? 16 : 24)
        )
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        #endif
        .fleetOverviewID("dashboard.chains")
    }

    private var assumptionsSheet: some View {
        FleetSoloOddsAssumptionsSheet(window: selectedOddsWindow, isDemo: fleet.isDemo)
    }

    private var loadIdentity: LoadIdentity {
        #if HASHFLEET_DESKTOP_ADAPTER
        // The offline fixture can populate before the launched window gets focus.
        // Public data still requires an active scene and explicit preference.
        let phase: ScenePhase = if fleet.isDemo { .active } else if window == nil { .inactive } else { scenePhase }
        #else
        let phase = scenePhase
        #endif
        return LoadIdentity(enabled: canLoad, demo: fleet.isDemo, phase: phase)
    }

    @MainActor private func refresh(_ identity: LoadIdentity) async {
        guard !Task.isCancelled else { return }
        guard identity.enabled, identity.phase == .active else { insights.cancel(); return }
        insights.setDemo(identity.demo)
        while !Task.isCancelled {
            await insights.refresh()
            #if HASHFLEET_DESKTOP_ADAPTER
            if !Task.isCancelled { clock = .now }
            #endif
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
        }
    }

    private var previewHeader: some View {
        HStack(spacing: 4) {
            Text("Solo odds")
                .fleetFont(.subheadline, weight: .semibold)
                .fleetOverviewID("dashboard.soloOddsTitle", heading: true)
            Spacer(minLength: 0)
            oddsWindowControls
            #if HASHFLEET_DESKTOP_ADAPTER
            Menu("Solo odds options") {
                Button("Show assumptions") { presentedSheet = .assumptions }
                Button("Coins to show") { presentedSheet = .coins }
                if let onOpenNetwork {
                    Button("Network", action: onOpenNetwork)
                }
            }
            .desktopSidebarControl("Solo odds options", id: "dashboard.soloOptions")
            #else
            Menu {
                Button("Show assumptions", systemImage: "info.circle") {
                    showingAssumptions = true
                }
                .accessibilityIdentifier("dashboard.soloAssumptions")
                Button("Coins to show", systemImage: "line.3.horizontal.decrease") { previewDestination = .coins }
                    .accessibilityIdentifier("dashboard.coinSelection")
                Button("Network", systemImage: "globe") { previewDestination = .network }
                    .accessibilityIdentifier("dashboard.networkDetails")
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(cardSecondary)
                    .frame(width: 24, height: 24)
                    .background(FleetTheme.raised, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .fleetDesignedMenu()
            .accessibilityLabel("Solo odds options")
            .accessibilityIdentifier("dashboard.soloOptions")
            #endif
        }
    }

    private func standardHeader(now: Date) -> some View {
        HStack {
            HStack(spacing: 6) {
                brandMark("light.beacon.max.fill", color: cardAccent)
                brandMark("cpu.fill", color: adaptiveSurface ? FleetTheme.positive : FleetTheme.panelPositive)
                Text("Solo odds")
                    .fleetOverviewID("dashboard.soloOddsTitle", heading: true)
            }
            .fleetFont(.caption, weight: .semibold)
            #if !HASHFLEET_DESKTOP_ADAPTER
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Solo odds")
            #endif
            Spacer()
            coinSelectionLink(now: now)
            #if !HASHFLEET_DESKTOP_ADAPTER
            networkLink
            if insights.isLoading { ProgressView().controlSize(.mini) }
            #else
            if let onOpenNetwork {
                Button(action: onOpenNetwork) {
                    oddsActionLabel("Network", icon: .globe, tint: cardInk)
                }
                .desktopSidebarControl("Network", id: "dashboard.networkDetails", help: "Open Network insights")
                .buttonStyle(.plain)
            }
            if insights.isLoading { ProgressView("Checking chain data") }
            #endif
        }
    }

    @ViewBuilder
    private func coinRows(now: Date) -> some View {
        if !FleetChainDataPolicy.canDisplay(isDemo: fleet.isDemo,
                                           externalDataEnabled: fleet.preferences.externalDataEnabled) {
            Text("External data is off. Enable it in Fleet preferences to see public chain and pool statistics.")
                .fleetFont(.caption).fleetOverviewInk(cardSecondary)
        } else {
            let groups = ActiveMiningCoins.groups(devices: fleet.devices, snapshots: fleet.snapshots,
                                                  now: now, isDemo: fleet.isDemo)
            let activeByCoin = Dictionary(uniqueKeysWithValues: groups.map { ($0.coin, $0) })
            let displayedCoins = FleetCoinVisibility.displayed(active: groups.map(\.coin),
                configured: FleetCoinVisibility.configured(devices: fleet.devices, snapshots: fleet.snapshots),
                custom: fleet.preferences.dashboardCoins)
            if displayedCoins.isEmpty {
                Text(fleet.preferences.dashboardCoins == nil
                    ? "No coin detected yet. Choose coins to show, or wait for a miner reading."
                    : (compactPreview ? "No coins selected. Choose them in Solo odds options." : "No coins selected. Choose coins to show above."))
                    .fleetFont(.caption).fleetOverviewInk(cardSecondary)
                    .fleetOverviewID("dashboard.coinsEmpty")
            } else if groups.isEmpty && fleet.preferences.dashboardCoins == nil {
                Text("Active coin unavailable · showing configured coins")
                    .fleetFont(.caption2).fleetOverviewInk(cardSecondary)
            }

            ForEach(displayedCoins, id: \.self) { coin in
                chain(row: chainRow(coin: coin, group: activeByCoin[coin], now: now))
                if coin != displayedCoins.last {
                    Divider().overlay { cardSecondary.opacity(0.35) }
                        .padding(.vertical, compactPreview ? 3 : 0)
                }
            }
            if !compactPreview { standardAssumptions }
        }
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private func oddsActionLabel(_ title: String, icon: DesktopOddsSymbol.Kind, tint: Color) -> some View {
        HStack(spacing: 5) {
            DesktopOddsSymbol(kind: icon)
                .stroke(tint, style: .init(width: 1.4, cap: .round, join: .round))
                .frame(width: 13, height: 13)
                .desktopDecorativeArtwork()
            Text(title)
                .fleetFont(icon == .filter ? .caption2 : .caption, weight: icon == .info ? .medium : .semibold)
                .fleetOverviewInk(tint)
        }
        .frame(minWidth: 44, minHeight: icon == .info ? 32 : 28)
    }
    #endif

    private var standardAssumptions: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Button { presentedSheet = .assumptions } label: {
            oddsActionLabel("Odds assumptions", icon: .info, tint: cardSecondary)
        }
        .desktopSidebarControl("Odds assumptions", id: "dashboard.soloAssumptions")
        .buttonStyle(.plain)
        #else
        Button {
            showingAssumptions = true
        } label: {
            Label("Odds assumptions", systemImage: "info.circle")
                .fleetFont(.caption, weight: .medium)
                .foregroundStyle(cardSecondary)
                .frame(minHeight: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("dashboard.soloAssumptions")
        #endif
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private var networkPage: some View {
        NetworkInsightsView(fleet: fleet, insights: insights)
            .foregroundStyle(FleetTheme.ink)
            .tint(FleetTheme.accent)
    }

    private var networkLink: some View {
        NavigationLink {
            networkPage
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe")
                    .fleetFont(.caption, weight: .semibold)
                    .frame(width: 20, height: 20)
                Text("Network")
                    .lineLimit(1)
            }
            .fleetFont(.caption, weight: .semibold).frame(minHeight: 28)
        }
        .accessibilityIdentifier("dashboard.networkDetails")
    }
    #endif

    private func coinSelectionPage(now: Date) -> some View {
        FleetCoinSelectionView(preferences: fleet.preferences, automaticCoins: automaticCoins(now: now))
            #if !HASHFLEET_DESKTOP_ADAPTER
            .foregroundStyle(FleetTheme.ink)
            .tint(FleetTheme.accent)
            #endif
    }

    private func coinSelectionLink(now: Date) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Button { presentedSheet = .coins } label: {
            oddsActionLabel("Coins", icon: .filter, tint: cardSecondary)
        }
        .desktopSidebarControl("Coins to show", id: "dashboard.coinSelection", help: "Choose which coins appear in solo odds.")
        .buttonStyle(.plain)
        .fleetTourTarget("guide.coinSelection")
        #else
        NavigationLink {
            coinSelectionPage(now: now)
        } label: {
            Label("Coins", systemImage: "line.3.horizontal.decrease")
                .fleetFont(.caption2, weight: .semibold)
                .foregroundStyle(cardSecondary)
                .lineLimit(1)
                .frame(minWidth: 44, minHeight: 28)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Coins to show")
        .accessibilityHint("Choose which coins appear in solo odds.")
        .accessibilityIdentifier("dashboard.coinSelection")
        .fleetTourTarget("guide.coinSelection")
        #endif
    }

    private var prefersStackedOdds: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        textScale >= FleetTypography.expandedTextScale
        #else
        dynamicTypeSize.isAccessibilitySize
        #endif
    }

    @ViewBuilder
    private var oddsWindowHeader: some View {
        if prefersStackedOdds {
            stackedOddsWindowHeader
        } else {
            FleetHorizontalFit {
                HStack(alignment: .center, spacing: 8) {
                    oddsWindowSummary
                    Spacer(minLength: 0)
                    oddsWindowControls
                }
            } fallback: {
                stackedOddsWindowHeader
            }
        }
    }

    private var stackedOddsWindowHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            oddsWindowSummary
            HStack {
                Spacer(minLength: 0)
                oddsWindowControls
            }
        }
    }

    private var oddsWindowSummary: some View {
        Text("Continuous-rate chance · \(selectedOddsWindow.title)")
            .fleetFont(.caption2)
            .fleetOverviewInk(cardSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .layoutPriority(1)
            .fleetOverviewID("dashboard.soloOddsPeriod")
    }

    private var oddsWindowControls: some View {
        HStack(spacing: compactPreview ? 0 : 2) {
            ForEach(SoloOddsWindow.allCases) { window in
                let selected = window == selectedOddsWindow
                #if HASHFLEET_DESKTOP_ADAPTER
                Button {
                    selectedOddsWindow = window
                } label: {
                    Text(window.shortLabel)
                        .fleetFont(.caption2, weight: compactPreview && !selected ? .medium : .semibold)
                        .fleetOverviewInk(selected ? (compactPreview ? cardInk : cardAccent) : cardSecondary)
                        .padding(.horizontal, 5)
                        .frame(minWidth: 44, minHeight: 24)
                        .background {
                            if selected {
                                if compactPreview {
                                    Capsule().fill(cardInk.opacity(0.13)).padding(2)
                                } else {
                                    RoundedRectangle(cornerRadius: 6).fill(cardAccent.opacity(0.16)).padding(2)
                                }
                            }
                        }
                        .frame(minHeight: 28)
                }
                .desktopSidebarControl(window.accessibilityLabel, id: "dashboard.soloOddsWindow.\(window.rawValue)",
                                       status: selected ? "Selected" : "")
                .buttonStyle(.plain)
                #else
                Button {
                    selectedOddsWindow = window
                } label: {
                    if compactPreview {
                        Text(window.shortLabel)
                            .fleetFont(.caption2, weight: selected ? .semibold : .medium).monospacedDigit()
                            .foregroundStyle(selected ? cardInk : cardSecondary)
                            .frame(width: 44, height: 24)
                            .background {
                                if selected { Capsule().fill(cardInk.opacity(0.13)).padding(2) }
                            }
                            .frame(minHeight: 28)
                            .contentShape(Rectangle())
                    } else {
                        Text(window.shortLabel)
                            .fleetFont(.caption2, weight: .semibold).monospacedDigit()
                            .foregroundStyle(selected ? cardAccent : cardSecondary)
                            .frame(minWidth: 44, minHeight: 24)
                            .background {
                                if selected {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(cardAccent.opacity(0.16))
                                        .padding(2)
                                }
                            }
                            .frame(minHeight: 28)
                            .contentShape(Rectangle())
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityLabel(window.accessibilityLabel)
                .accessibilityIdentifier("dashboard.soloOddsWindow.\(window.rawValue)")
                #endif
            }
        }
        .background {
            if compactPreview {
                Capsule().fill(FleetTheme.raised).frame(height: 24)
            } else {
                RoundedRectangle(cornerRadius: 8).fill(adaptiveSurface ? FleetTheme.raised : FleetTheme.charcoal).frame(height: 24)
            }
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Solo odds window")
        #endif
        .fleetOverviewID("dashboard.soloOddsWindows")
    }

    private func automaticCoins(now: Date) -> [MiningPoolCoin] {
        FleetCoinVisibility.displayed(
            active: ActiveMiningCoins.groups(devices: fleet.devices, snapshots: fleet.snapshots,
                now: now, isDemo: fleet.isDemo).map(\.coin),
            configured: FleetCoinVisibility.configured(devices: fleet.devices, snapshots: fleet.snapshots),
            custom: nil)
    }

    /// One row's resolved inputs for the active-coin comparison.
    struct ChainRow {
        let coin: MiningPoolCoin
        let usd: Double?
        let difficulty: Double?
        let height: Int?
        let fresh: Bool
        let priceFresh: Bool
        let rate: Double?
        let source: String
        let miners: Int
        let reward: Double?
        var oddsOverride: String?
    }

    private func chain(row: ChainRow) -> some View {
        let coin = row.coin
        let ticker = coin.ticker
        let fresh = row.fresh
        let rate = row.rate
        let difficulty = row.difficulty
        let problem = row.oddsOverride ?? (rate == nil ? "Miner hashrate unavailable" : nil)
        let odds = problem.map { ChainObservation.OddsReading(summary: $0) }
            ?? ChainObservation.oddsReading(hashrateHPS: rate, difficulty: difficulty,
                                            fresh: fresh, duration: selectedOddsWindow.duration)
        let miners = row.miners
        let displayedTicker = compactPreview ? ticker : (insights.coinMarkets[coin]?.ticker ?? ticker)
        let reward = row.reward.map {
            $0.formatted(.number.precision(.fractionLength(0...(coin == .xec ? 2 : 8)))) + " " + ticker
        } ?? "Unavailable"
        let valuePerBlock = ChainObservation.blockValueUSD(reward: row.reward, priceUSD: row.usd, priceFresh: row.priceFresh)
            .map(blockValueText)
        let spoken = "Block reward \(reward). \(valuePerBlock ?? unavailableBlockValue). " +
            "\(displayedTicker), \(miners) active miners, hashrate \(InsightsFormat.hashrate(rate)), " +
            "Full-time \(selectedOddsWindow.title) scenario, rotation not applied. Chance \(odds.fullLabel). " +
            "Difficulty \(difficulty.map(InsightsFormat.compact) ?? "unavailable"), " +
            "height \(row.height.map(FleetFormat.blockHeight) ?? "unavailable"). " +
            "\(row.source)\(fresh ? "" : ", stale or unavailable")."
        let id = "dashboard.chain.\(ticker)"
        return Group {
            if compactPreview {
                compactCoinRow(coin: coin, miners: miners, odds: odds, reward: reward, valuePerBlock: valuePerBlock,
                               id: id, spoken: spoken)
            } else {
                FleetHorizontalFit {
                    HStack(alignment: .center, spacing: 8) {
                        chainIdentity(coin: coin, ticker: displayedTicker, miners: miners, id: id, spoken: spoken)
                        chainOdds(odds)
                        Spacer(minLength: 0)
                        standardBlockReward(reward, valuePerBlock: valuePerBlock)
                    }
                } fallback: {
                    VStack(alignment: .leading, spacing: compact ? 2 : 5) {
                        chainIdentity(coin: coin, ticker: displayedTicker, miners: miners, id: id, spoken: spoken)
                        chainOdds(odds)
                        standardBlockReward(reward, valuePerBlock: valuePerBlock)
                    }
                }
            }
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(id)
        #endif
        .fleetTourTarget("guide.chain.\(ticker)")
    }

    private func chainOdds(_ odds: ChainObservation.OddsReading) -> some View {
        rowText(odds.fullLabel).fleetChainNumberFont(.caption)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func compactCoinRow(coin: MiningPoolCoin, miners: Int,
                                odds: ChainObservation.OddsReading, reward: String, valuePerBlock: String?,
                                id: String, spoken: String) -> some View {
        let blockReward = VStack(alignment: .leading, spacing: 1) {
            rowText("Block reward").fleetFont(.caption2).fleetOverviewInk(cardSecondary)
            HStack(spacing: 5) {
                FleetChainCoinIcon(coin: coin, ticker: coin.ticker, size: 17)
                rowText(reward, id: id, spoken: spoken).fleetChainNumberFont(.subheadline, weight: .bold)
                    .fixedSize(horizontal: false, vertical: true)
            }
            blockValue(valuePerBlock)
        }
        let chance = VStack(alignment: .leading, spacing: 1) {
            rowText("\(selectedOddsWindow.title) chance").fleetFont(.caption2).fleetOverviewInk(cardSecondary)
            rowText(odds.compactLabel).fleetChainNumberFont(.subheadline, weight: .semibold)
                .fixedSize(horizontal: false, vertical: true)
            if miners == 0 || odds.reciprocal != nil {
                rowText(miners == 0 ? "Fleet scenario" : odds.summary)
                    .fleetChainNumberFont(.caption).fleetOverviewInk(cardSecondary)
            }
        }
        return FleetHorizontalFit {
            HStack(alignment: .top, spacing: 12) {
                blockReward.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                chance.fixedSize(horizontal: true, vertical: false)
            }
        } fallback: {
            VStack(alignment: .leading, spacing: 6) {
                blockReward
                chance
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var unavailableBlockValue: String {
        insights.isLoading && !fleet.isDemo ? "Checking USD value…" : "USD value unavailable"
    }

    private func blockValueText(_ value: Double) -> String {
        let currency = FloatingPointFormatStyle<Double>.Currency(code: "USD")
        if value > 0 && value < 0.01 {
            return "Less than \(0.01.formatted(currency)) per block"
        }
        let amount = value.formatted(currency.precision(.fractionLength(value >= 1_000 || value == 0 ? 0 : 2)))
        return "≈ \(amount) per block"
    }

    private func chainIdentity(coin: MiningPoolCoin, ticker: String, miners: Int, id: String, spoken: String) -> some View {
        HStack(spacing: 8) {
            FleetChainCoinIcon(coin: coin, ticker: ticker, size: 24)
            VStack(alignment: .leading, spacing: 2) {
                rowText(ticker, id: id, spoken: spoken).fleetFont(.caption, weight: .bold)
                rowText(miners > 0 ? "\(miners) miner\(miners == 1 ? "" : "s")" : "Full fleet")
                    .fleetFont(.caption2)
                    .fleetOverviewInk(cardInk)
            }
            .frame(minWidth: 30, alignment: .leading)
        }
    }

    private func standardBlockReward(_ reward: String, valuePerBlock: String?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            rowText("Block reward").fleetFont(.caption2).fleetOverviewInk(cardSecondary)
            rowText(reward).fleetChainNumberFont(.caption, weight: .semibold)
            blockValue(valuePerBlock)
        }
    }

    private func blockValue(_ valuePerBlock: String?) -> some View {
        rowText(valuePerBlock ?? unavailableBlockValue)
            .fleetChainNumberFont(.caption, weight: .medium)
            .fleetOverviewInk(valuePerBlock == nil ? cardSecondary : cardAccent)
    }

    @ViewBuilder private func rowText(_ text: String, id: String? = nil, spoken: String? = nil) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        if let id {
            Text(text).desktopTextAccessibility(id: id, spokenText: spoken)
        } else {
            Text(text).desktopDecorativeText()
        }
        #else
        Text(text)
        #endif
    }

    private func brandMark(_ symbol: String, color: Color) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        FleetOverviewGlyph(kind: symbol == "cpu.fill" ? .controls : .sparkles, tint: color, size: 14)
            .frame(width: 20, height: 20)
        #else
        Image(systemName: symbol)
            .fleetFont(.caption, weight: .semibold)
            .foregroundStyle(color)
            .frame(width: 20, height: 20)
            .accessibilityHidden(true)
        #endif
    }

    private struct LoadIdentity: Equatable {
        let enabled: Bool
        let demo: Bool
        let phase: ScenePhase
    }
}

struct FleetChainCoinIcon: View {
    let coin: MiningPoolCoin
    let ticker: String
    let size: Double

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopMinerCoinIcon(coin: coin, ticker: ticker, size: size)
        #else
        CoinGeckoIcon(coin: coin, fallbackTicker: ticker, size: size)
        #endif
    }
}

private extension View {
    func fleetChainNumberFont(_ style: Font.TextStyle, weight: Font.Weight? = nil) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        fleetFont(style, weight: weight, design: .monospaced)
        #else
        fleetFont(style, weight: weight).monospacedDigit()
        #endif
    }
}
