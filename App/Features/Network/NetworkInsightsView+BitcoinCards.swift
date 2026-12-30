#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension NetworkInsightsView {
    func priceCard(_ network: NetworkSnapshot, now: Date) -> some View {
        InsightsSourceCard(title: "BTC · USD", result: network.price, isDemo: insights.isDemo, now: now, symbol: "bitcoinsign") {
            let priceText = $0.usd.map { $0.formatted(.currency(code: "USD")) } ?? "Not reported"
            Text(priceText)
                .fleetFont(.title2, weight: .bold)
#if !HASHFLEET_DESKTOP_ADAPTER
                .monospacedDigit()
#endif
#if !HASHFLEET_DESKTOP_ADAPTER
                .lineLimit(isAccessibilityTextSize ? nil : 1)
                .minimumScaleFactor(0.72)
#else
                .lineLimit(1)
#endif
#if !HASHFLEET_DESKTOP_ADAPTER
                .fleetNumericUpdate(priceText, reduceMotion: reduceMotion)
#endif
        }.accessibilityIdentifier("insights.price")
    }

    func miningCard(_ network: NetworkSnapshot, now: Date) -> some View {
        InsightsSourceCard(
            title: "Network difficulty & hashrate",
            result: network.mining,
            isDemo: insights.isDemo,
            now: now,
            symbol: "gauge.with.dots.needle.67percent"
        ) { value in
            InsightsMetricColumns(metrics: [
                .init(title: "Hashrate estimate", value: InsightsFormat.hashrate(value.hashrateHPS)),
                .init(
                    title: "Difficulty",
                    value: value.difficulty.map { InsightsFormat.compact($0) } ?? "Not reported"
                )
            ])
            if let date = value.hashrateSampleAt {
                let stamp = date.formatted(date: .abbreviated, time: .shortened)
                Text("Latest sample \(stamp)")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityLabel("Latest historical sample \(stamp)")
            }
        }.accessibilityIdentifier("insights.mining")
    }

    func latestBlockCard(_ network: NetworkSnapshot, now: Date) -> some View {
        InsightsSourceCard(
            title: "Latest block",
            result: network.tipHeight,
            isDemo: insights.isDemo,
            now: now,
            symbol: "cube"
        ) { height in
            let blockHeight = FleetFormat.blockHeight(height)
            Text(blockHeight)
                .fleetFont(.title2, weight: .bold)
#if !HASHFLEET_DESKTOP_ADAPTER
                .monospacedDigit()
#endif
                .accessibilityLabel("Block height \(blockHeight)")
            let subsidy = SoloMiningMath.blockSubsidyBTC(atHeight: height).map {
                $0.formatted(.number.precision(.fractionLength(0...8))) + " BTC"
            } ?? "Not available"
            Text("Subsidy \(subsidy), before fees")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }.accessibilityIdentifier("insights.latestBlock")
    }

    func mempoolFeeCard(_ network: NetworkSnapshot, now: Date) -> some View {
        InsightsSourceCard(
            title: "Fee estimates",
            result: network.fees,
            isDemo: insights.isDemo,
            now: now,
            symbol: "bolt"
        ) { value in
            InsightsMetricColumns(metrics: [
                .init(
                    title: "Fastest",
                    value: InsightsFormat.feeRate(value.fastestFee),
                    unit: InsightsFormat.feeUnit(value.fastestFee),
                    caption: "~10 min"
                ),
                .init(
                    title: "Normal",
                    value: InsightsFormat.feeRate(value.halfHourFee),
                    unit: InsightsFormat.feeUnit(value.halfHourFee),
                    caption: "~30 min"
                ),
                .init(
                    title: "Hour",
                    value: InsightsFormat.feeRate(value.hourFee),
                    unit: InsightsFormat.feeUnit(value.hourFee),
                    caption: "~1 hour"
                ),
                .init(
                    title: "Economy",
                    value: InsightsFormat.feeRate(value.economyFee),
                    unit: InsightsFormat.feeUnit(value.economyFee),
                    caption: "~1+ hour"
                )
            ])
            Text("Suggested transaction fees, not confirmation guarantees or mining revenue.").fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }.accessibilityIdentifier("insights.fees")
    }

    func backlogCard(_ network: NetworkSnapshot, now: Date) -> some View {
        InsightsSourceCard(
            title: "Waiting transactions",
            result: network.backlog,
            isDemo: insights.isDemo,
            now: now,
            symbol: "list.bullet"
        ) { value in
            InsightsRow("Transactions", value: value.transactionCount?.formatted() ?? "Not reported")
            InsightsRow(
                "Virtual size",
                value: value.virtualSizeBytes.map { "\(FleetFormat.number(Double($0) / 1e6, decimals: 2)) vMB" }
                    ?? "Not reported"
            )
            InsightsRow(
                "Total pending fees",
                value: value.totalFeeSatoshis.map { "\(FleetFormat.number(Double($0) / 1e8, decimals: 8)) BTC" }
                    ?? "Not reported"
            )
        }.accessibilityIdentifier("insights.backlog")
    }
}
