import SwiftUI
import HashFleetCore

extension ChainObservation {
    static func blockValueUSD(reward: Double?, priceUSD: Double?, priceFresh: Bool) -> Double? {
        guard priceFresh, let reward, reward.isFinite, reward >= 0,
            let priceUSD, priceUSD.isFinite, priceUSD > 0 else { return nil }
        let value = reward * priceUSD
        return value.isFinite && (reward == 0 || value > 0) ? value : nil
    }

    /// Tip APIs identify the last block; a pool's reported height may instead be the candidate.
    /// At a reward boundary, an ambiguous height can't establish the next block's subsidy.
    static func blockReward<Value>(
        for coin: MiningPoolCoin, observation: MiningDataResult<Value>?, now: Date,
        poolHeight: Bool = false, height: (Value) -> Int?
    ) -> Double? {
        guard isFresh(observation, now: now),
            let reported = observation?.value.flatMap(height),
            let next = nextHeight(reported),
            let reward = blockSubsidy(for: coin, height: next),
            !poolHeight || blockSubsidy(for: coin, height: reported) == reward
        else { return nil }
        return reward
    }

    private static func blockSubsidy(for coin: MiningPoolCoin, height: Int) -> Double? {
        switch coin {
        case .btc, .bch, .bc2, .bch2:
            return SoloMiningMath.blockSubsidyBTC(atHeight: height)
        case .xec:
            // A displayed XEC is 100 base units, versus 100 million per BTC.
            return SoloMiningMath.blockSubsidyBTC(atHeight: height).map { $0 * 1_000_000 }
        case .dgb:
            // Mainnet's DigiSpeed schedule. No historical, pre-fork reward is inferred.
            let forkHeight = 1_430_000
            guard height >= forkHeight else { return nil }
            let periods = (height - forkHeight) / 175_200
            let unitsPerCoin: UInt64 = 100_000_000
            var units = 2_157 * unitsPerCoin / 2
            for _ in 0..<periods {
                units = units * 98_884 / 100_000
                if units < unitsPerCoin { return 0 }
            }
            return Double(units) / Double(unitsPerCoin)
        }
    }
}

/// Per-coin network data resolution for FleetChainCard, split out for file/type length.
/// Odds retain their dedicated public sources and existing SoloFury fallback.
extension FleetChainCard {
    struct ChainNetworkData {
        let usd: Double?
        let difficulty: Double?
        let height: Int?
        let fresh: Bool
        let priceFresh: Bool
        let source: String
        var problem: String?
    }

    /// Fallbacks to the whole-fleet hashrate when no miner actively reports this coin.
    func chainRow(coin: MiningPoolCoin, group: ActiveMiningCoins.Group?, now: Date) -> ChainRow {
        let data = networkData(for: coin, now: now)
        return ChainRow(
            coin: coin,
            usd: data.usd,
            difficulty: data.difficulty,
            height: data.height,
            fresh: data.fresh,
            priceFresh: data.priceFresh,
            rate: group.map { $0.rateHPS } ?? ChainObservation.freshFleetRateHPS(devices: fleet.devices, snapshots: fleet.snapshots, now: now, isDemo: fleet.isDemo),
            source: data.source,
            miners: group?.miners ?? 0,
            reward: compactPreview ? blockReward(for: coin, now: now) : nil,
            oddsOverride: data.problem
        )
    }

    private func blockReward(for coin: MiningPoolCoin, now: Date) -> Double? {
        switch coin {
        case .btc:
            return ChainObservation.blockReward(for: coin, observation: insights.network?.tipHeight, now: now,
                                                height: { $0 })
        case .bch, .xec, .dgb:
            let stats = coin == .bch ? insights.cash : (coin == .xec ? insights.xec : insights.dgb)
            return ChainObservation.blockReward(for: coin, observation: stats, now: now, height: \.tipHeight)
        case .bc2, .bch2:
            return ChainObservation.blockReward(for: coin, observation: insights.poolNetworks[coin], now: now,
                                                poolHeight: true, height: \.blockHeight)
        }
    }

    func networkData(for coin: MiningPoolCoin, now: Date) -> ChainNetworkData {
        let primary = primaryNetworkData(for: coin, now: now)
        guard primary.problem != nil, coin != .dgb else { return primary }
        let pool = insights.poolNetworks[coin]
        let problem = ChainObservation.networkProblem(pool, difficulty: pool?.value?.networkDifficulty, now: now)
        guard problem == nil || coin == .bc2 || coin == .bch2 else { return primary }
        return ChainNetworkData(usd: primary.usd,
            difficulty: pool?.value?.networkDifficulty, height: pool?.value?.blockHeight,
            fresh: problem == nil, priceFresh: primary.priceFresh,
            source: "SoloFury · pool-reported network", problem: problem)
    }

    func primaryNetworkData(for coin: MiningPoolCoin, now: Date) -> ChainNetworkData {
        switch coin {
        case .btc:
            return btcNetworkData(now: now)
        case .bch:
            return bchNetworkData(now: now)
        case .xec:
            return xecNetworkData(now: now)
        case .dgb:
            return dgbNetworkData(now: now)
        case .bc2, .bch2:
            return unverifiedNetworkData(for: coin, now: now)
        }
    }

    func btcNetworkData(now: Date) -> ChainNetworkData {
        ChainNetworkData(
            usd: insights.network?.price.value?.usd,
            difficulty: insights.network?.mining.value?.difficulty,
            height: insights.network?.tipHeight.value,
            fresh: ChainObservation.isFresh(insights.network?.mining, now: now),
            priceFresh: ChainObservation.isFresh(insights.network?.price, now: now),
            source: "mempool.space",
            problem: ChainObservation.networkProblem(insights.network?.mining,
                difficulty: insights.network?.mining.value?.difficulty, now: now)
        )
    }

    func bchNetworkData(now: Date) -> ChainNetworkData {
        ChainNetworkData(
            usd: insights.cash?.value?.usd,
            difficulty: insights.cash?.value?.difficulty,
            height: insights.cash?.value?.tipHeight,
            fresh: ChainObservation.isFresh(insights.cash, now: now),
            priceFresh: ChainObservation.isFresh(insights.cash, now: now),
            source: "Blockchair",
            problem: ChainObservation.networkProblem(insights.cash,
                difficulty: insights.cash?.value?.difficulty, now: now)
        )
    }

    func xecNetworkData(now: Date) -> ChainNetworkData {
        // The offline preview already has an XEC quote in its sample stats. The live
        // path continues to use its independently timestamped CoinGecko observation.
        let sample = compactPreview && fleet.isDemo ? insights.xec : nil
        let sampleUSD = sample?.value?.usd
        return ChainNetworkData(
            usd: sampleUSD ?? insights.coinMarkets[.xec]?.currentPriceUSD,
            difficulty: insights.xec?.value?.difficulty,
            height: insights.xec?.value?.tipHeight,
            fresh: ChainObservation.isFresh(insights.xec, now: now),
            priceFresh: sampleUSD != nil ? ChainObservation.isFresh(sample, now: now)
                : ChainObservation.isFresh(insights.coinMarketsResult, now: now),
            source: MiningInsightsEndpoint.xecStats.sourceName,
            problem: ChainObservation.networkProblem(insights.xec,
                difficulty: insights.xec?.value?.difficulty, now: now)
        )
    }

    func dgbNetworkData(now: Date) -> ChainNetworkData {
        ChainNetworkData(
            usd: insights.dgb?.value?.usd ?? insights.coinMarkets[.dgb]?.currentPriceUSD,
            difficulty: insights.dgb?.value?.difficulty,
            height: insights.dgb?.value?.tipHeight,
            fresh: ChainObservation.isFresh(insights.dgb, now: now),
            priceFresh: insights.dgb?.value?.usd != nil
                ? ChainObservation.isFresh(insights.dgb, now: now)
                : ChainObservation.isFresh(insights.coinMarketsResult, now: now),
            source: MiningInsightsEndpoint.dgbStats.sourceName,
            problem: ChainObservation.networkProblem(insights.dgb,
                difficulty: insights.dgb?.value?.difficulty, now: now)
        )
    }

    func unverifiedNetworkData(for coin: MiningPoolCoin, now: Date) -> ChainNetworkData {
        ChainNetworkData(
            usd: insights.coinMarkets[coin]?.currentPriceUSD,
            difficulty: nil,
            height: nil,
            fresh: false,
            priceFresh: ChainObservation.isFresh(insights.coinMarketsResult, now: now),
            source: "No verified network difficulty source",
            problem: "No verified difficulty source"
        )
    }

}

struct FleetCoinSelectionView: View {
    @Bindable var preferences: FleetPreferences
    let automaticCoins: [MiningPoolCoin]
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isAutomatic: Bool { preferences.dashboardCoins == nil }
    private var visibleCount: Int { preferences.dashboardCoins?.count ?? automaticCoins.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                introduction
                automaticControl

                VStack(alignment: .leading, spacing: 10) {
                    FleetSectionLabel(
                        title: isAutomatic ? "Automatically shown" : "Choose visible coins",
                        subtitle: visibleCount == 1 ? "1 coin shown" : "\(visibleCount) coins shown"
                    )
                    .accessibilityIdentifier("coinSelection.summary")
                    if !isAutomatic { selectionActions }
                    if isAutomatic && automaticCoins.isEmpty {
                        MonitoringNoteRow(symbol: "circle.dashed", message: "No active or configured coins to show.")
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fleetCard(padding: 14, cornerRadius: 16)
                    } else {
                        FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 3,
                                             minimumColumnWidth: 248, spacing: 9) {
                            ForEach(isAutomatic ? automaticCoins : FleetCoinVisibility.order, id: \.self) { coin in
                                coinTile(coin)
                            }
                        }
                    }
                }

                MonitoringNoteRow(symbol: "info.circle", message: FleetDeviceCopy.current.coinSelectionFooter)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
        }
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
        .tint(FleetTheme.accent)
        #if os(macOS)
        .toggleStyle(FleetSettingsSwitchStyle())
        #else
        .toggleStyle(.switch)
        #endif
        .fleetAppNavigation { $0.navigationTitle("Coins to show") }
        .navigationBarTitleDisplayMode(.inline)
    }

    private var introduction: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 14))
        return layout {
            VStack(alignment: .leading, spacing: 6) {
                Text("Your Solo odds lineup")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                Text("Choose which coins appear on your fleet dashboard.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "line.3.horizontal.decrease.circle.fill")
                .font(.system(size: FleetLayout.isMac ? 39 : 32, weight: .medium))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: FleetLayout.isMac ? 84 : 59, height: FleetLayout.isMac ? 66 : 59)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
        }
        .padding(FleetLayout.isMac ? 22 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var automaticControl: some View {
        Toggle(isOn: Binding(get: { isAutomatic }, set: {
            preferences.dashboardCoins = $0 ? nil : Set(automaticCoins)
        })) {
            FleetSettingsCardHeader(title: "Automatic selection",
                subtitle: "Use active coins first, with configured coins as a fallback.",
                symbol: "sparkles")
        }
        .frame(minHeight: 44)
        .fleetCard(padding: 13, cornerRadius: 18)
        .accessibilityLabel("Automatic selection")
        .accessibilityHint("Use active coins first, with configured coins as a fallback.")
        .accessibilityIdentifier("coinSelection.automatic")
    }

    private var selectionActions: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button("Select all") { preferences.dashboardCoins = Set(FleetCoinVisibility.order) }
                .accessibilityIdentifier("coinSelection.all")
            Button("Clear selection") { preferences.dashboardCoins = [] }
                .accessibilityIdentifier("coinSelection.none")
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
    }

    @ViewBuilder private func coinTile(_ coin: MiningPoolCoin) -> some View {
        if isAutomatic {
            coinLabel(coin).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .fleetCard(padding: 8, cornerRadius: 15)
        } else {
            Toggle(isOn: Binding(get: { preferences.dashboardCoins?.contains(coin) == true }, set: { enabled in
                var selected = preferences.dashboardCoins ?? []
                if enabled { selected.insert(coin) } else { selected.remove(coin) }
                preferences.dashboardCoins = selected
            })) { coinLabel(coin) }
                .frame(minHeight: 44)
                .fleetCard(padding: 8, cornerRadius: 15)
                .accessibilityIdentifier("coinSelection.\(coin.ticker)")
                .fleetTourTarget("guide.coin.\(coin.ticker)")
        }
    }

    private func coinLabel(_ coin: MiningPoolCoin) -> some View {
        HStack(spacing: 9) {
            CoinGeckoIcon(coin: coin, fallbackTicker: coin.ticker, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(MiningCoin(rawValue: coin.ticker)?.fullName ?? coin.ticker)
                    .fleetFont(.subheadline, weight: .semibold)
                Text(coin.ticker).fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}
