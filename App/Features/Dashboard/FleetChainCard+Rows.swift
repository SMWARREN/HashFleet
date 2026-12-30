#if HASHFLEET_DESKTOP_ADAPTER
@_spi(Backends) import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension FleetChainCard {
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

    func chain(row: ChainRow) -> some View {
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
                compactCoinRow(row, odds: odds, reward: reward, valuePerBlock: valuePerBlock,
                               accessibility: .init(id: id, spoken: spoken))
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

    private struct RowAccessibility {
        let id: String
        let spoken: String
    }

    private func compactCoinRow(
        _ row: ChainRow, odds: ChainObservation.OddsReading, reward: String, valuePerBlock: String?,
        accessibility: RowAccessibility
    ) -> some View {
        let coin = row.coin
        let miners = row.miners
        let blockReward = VStack(alignment: .leading, spacing: 1) {
            rowText("Block reward").fleetFont(.caption2).fleetOverviewInk(cardSecondary)
            HStack(spacing: 5) {
                FleetChainCoinIcon(coin: coin, ticker: coin.ticker, size: 17)
                rowText(reward, id: accessibility.id, spoken: accessibility.spoken).fleetChainNumberFont(.subheadline, weight: .bold)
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
