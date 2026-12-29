#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension NetworkInsightsView {
    internal func poolNetworkCard(
        _ coin: MiningPoolCoin, result: MiningDataResult<SoloFuryPoolStats>, now: Date
    ) -> some View {
        let name = MiningCoin(rawValue: coin.ticker)?.fullName ?? coin.ticker
        let identifier = "insights.poolNetwork.\(coin.ticker)"
        return InsightsSourceCard(title: name, result: result, isDemo: insights.isDemo, now: now, coin: coin) { value in
#if HASHFLEET_DESKTOP_ADAPTER
            VStack(alignment: .leading, spacing: 8) {
                poolNetworkMetricGroup("Network", symbol: "point.3.connected.trianglepath.dotted") {
                    poolNetworkMetric("Block height", value: value.blockHeight.map(FleetFormat.blockHeight) ?? "Not reported")
                        .accessibilityIdentifier("\(identifier).height")
                    poolNetworkMetric("Difficulty", value: value.networkDifficulty.map(InsightsFormat.compact) ?? "Not reported")
                        .accessibilityIdentifier("\(identifier).difficulty")
                }
                poolNetworkMetricGroup("SoloFury pool", symbol: "square.stack.3d.up") {
                    poolNetworkMetric("Hashrate · 1h", value: InsightsFormat.hashrate(value.totalHashRate1hrHPS))
                        .accessibilityIdentifier("\(identifier).hashrate")
                    poolNetworkMetric("Miners / workers", value: "\(value.totalMiners?.formatted() ?? "?") / \(value.totalWorkers?.formatted() ?? "?")")
                        .accessibilityIdentifier("\(identifier).counts")
                }
            }
#else
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            layout {
                poolNetworkMetricGroup("Network", symbol: "point.3.connected.trianglepath.dotted") {
                    poolNetworkMetric("Block height", value: value.blockHeight.map(FleetFormat.blockHeight) ?? "Not reported")
                        .accessibilityIdentifier("\(identifier).height")
                    poolNetworkMetric("Difficulty", value: value.networkDifficulty.map(InsightsFormat.compact) ?? "Not reported")
                        .accessibilityIdentifier("\(identifier).difficulty")
                }
                poolNetworkMetricGroup("SoloFury pool", symbol: "square.stack.3d.up") {
                    poolNetworkMetric("Hashrate · 1h", value: InsightsFormat.hashrate(value.totalHashRate1hrHPS))
                        .accessibilityIdentifier("\(identifier).hashrate")
                    poolNetworkMetric("Miners / workers", value: "\(value.totalMiners?.formatted() ?? "?") / \(value.totalWorkers?.formatted() ?? "?")")
                        .accessibilityIdentifier("\(identifier).counts")
                }
            }
#endif
        }
    }

    private func poolNetworkMetricGroup<Content: View>(
        _ title: String, symbol: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopLabel(title: title, symbol: symbol)
                .fleetFont(.caption, weight: .semibold)
                .foregroundColor(FleetTheme.accent)
#else
            Label(title, systemImage: symbol)
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityAddTraits(.isHeader)
#endif
            content()
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
#if HASHFLEET_DESKTOP_ADAPTER
        .background(FleetTheme.canvas.opacity(0.72))
#else
        .background(FleetTheme.canvas.opacity(0.72), in: RoundedRectangle(cornerRadius: 11))
#endif
    }

    private func poolNetworkMetric(_ title: String, value: String) -> some View {
#if HASHFLEET_DESKTOP_ADAPTER
        NetworkDesktopMetricRow(title: title, value: value)
#else
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
            Text(value)
                .fleetFont(.subheadline, weight: .semibold, design: .rounded)
                .monospacedDigit()
        }
        .accessibilityRepresentation { Text("\(title), \(value)") }
#endif
    }

    internal func additionalCoinCard(
        _ coin: MiningPoolCoin, result: MiningDataResult<BitcoinCashStatistics>, now: Date
    ) -> some View {
        InsightsSourceCard(title: "\(coin.ticker) · network", result: result, isDemo: insights.isDemo,
            now: now, symbol: "point.3.connected.trianglepath.dotted") { value in
            InsightsRow(coin == .dgb ? "SHA-256d network difficulty" : "Network difficulty",
                value: value.difficulty.map(InsightsFormat.compact) ?? "Not reported")
                .accessibilityIdentifier("insights.coinNetwork.\(coin.ticker).difficulty")
            InsightsRow("Block height", value: value.tipHeight.map(FleetFormat.blockHeight) ?? "Not reported")
                .accessibilityIdentifier("insights.coinNetwork.\(coin.ticker).height")
            if let price = value.usd {
                InsightsRow("\(coin.ticker) price", value: price.formatted(.currency(code: "USD")))
            }
            Text(coin == .dgb
                ? "DigiByte uses multiple mining algorithms. Only SHA-256d network difficulty is valid for these miners. Pool share difficulty is not network difficulty."
                : "This is eCash network data, not Bitcoin or Bitcoin Cash data.")
                .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
        }

    }

    internal func cashCard(_ cash: MiningDataResult<BitcoinCashStatistics>, now: Date) -> some View {
        InsightsSourceCard(
            title: "BCH · network",
            result: cash,
            isDemo: insights.isDemo,
            now: now,
            symbol: "bitcoinsign"
        ) { value in
            InsightsRow(
                "BCH price",
                value: value.usd.map { $0.formatted(.currency(code: "USD")) } ?? "Not reported"
            )
            InsightsRow(
                "Difficulty",
                value: value.difficulty.map(InsightsFormat.compact) ?? "Not reported"
            )
            InsightsRow("Block height", value: value.tipHeight.map(FleetFormat.blockHeight) ?? "Not reported")
            InsightsRow(
                "Mempool transactions",
                value: value.mempoolTransactions?.formatted() ?? "Not reported"
            )
            InsightsRow(
                "Network hashrate · 24 hours",
                value: InsightsFormat.hashrate(value.hashrate24HoursHPS)
            )
        }.accessibilityIdentifier("insights.cash")
    }

    internal func poolCard(_ pool: MiningDataResult<CKPoolSummary>, now: Date) -> some View {
        InsightsSourceCard(
            title: "CKPool · public pool",
            result: pool,
            isDemo: insights.isDemo,
            now: now,
            symbol: "square.stack.3d.up"
        ) { value in
            InsightsRow(
                "Pool hashrate · 1 hour",
                value: InsightsFormat.hashrate(value.hashrate1HourHPS)
            )
            InsightsRow(
                "Pool hashrate · 1 day",
                value: InsightsFormat.hashrate(value.hashrate1DayHPS)
            )
            InsightsRow("Users", value: value.users?.formatted() ?? "Not reported")
            InsightsRow("Workers", value: value.workers?.formatted() ?? "Not reported")
            Text("Pool-wide estimates, not your miner's local hashrate or a payout balance.")
                .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
        }
        .accessibilityIdentifier("insights.pool")
    }

    internal var hubLinks: some View {
        toolsAndLookupsSection
    }

    internal var toolsAndLookupsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopSectionLabel(title: "Tools & pool lookups")
            if let onOpenConnectedPools {
                desktopInsightsTile(title: "Connected pool stats", subtitle: "Hashrate & shares from your configured pools",
                                    id: "insights.poolHub", action: onOpenConnectedPools)
            }
            if let onOpenCKPoolLookup {
                desktopInsightsTile(title: "CKPool statistics", subtitle: "Look up solo worker stats for any address",
                                    id: "insights.lookup", action: onOpenCKPoolLookup)
            }
            desktopInsightsTile(title: "Pool network data", subtitle: "SoloFury network stats for multiple coins",
                                id: "insights.poolNetworks", action: { showingPoolNetworks = true })
#else
            FleetSectionLabel(title: "Tools & pool lookups")
            FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 3,
                                 minimumColumnWidth: 224, spacing: 12) {
                insightsActionTile(
                    title: "Connected pool stats",
                    subtitle: "Hashrate & shares from your configured pools",
                    icon: "square.stack.3d.up",
                    destination: AnyView(PoolStatsHubView(fleet: fleet)),
                    identifier: "insights.poolHub"
                )
                insightsActionTile(
                    title: "CKPool statistics",
                    subtitle: "Look up solo worker stats for any address",
                    icon: "magnifyingglass.circle",
                    destination: AnyView(CKPoolLookupView(insights: insights, fleet: fleet)),
                    identifier: "insights.lookup"
                )
                insightsActionTile(
                    title: "Pool network data",
                    subtitle: "SoloFury network stats for multiple coins",
                    icon: "network",
                    destination: AnyView(poolNetworkPage),
                    identifier: "insights.poolNetworks"
                )
            }
#endif
        }
    }

#if HASHFLEET_DESKTOP_ADAPTER
    private func desktopInsightsTile(title: String, subtitle: String, id: String,
                                     action: @escaping @MainActor @Sendable () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fleetFont(.headline, weight: .semibold)
                Text(subtitle).fleetFont(.caption).foregroundColor(FleetTheme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .desktopSidebarControl(title, id: id, help: subtitle)
    }
#else
    private func insightsActionTile(
        title: String,
        subtitle: String,
        icon: String,
        destination: AnyView,
        identifier: String
    ) -> some View {
        NavigationLink {
            destination
        } label: {
            HStack(spacing: 12) {
                ZStack {
#if HASHFLEET_DESKTOP_ADAPTER
                    NetworkDesktopSymbol(name: icon, size: 22)
#else
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(FleetTheme.accent.opacity(0.12))
                        .frame(width: 36, height: 36)
                    Image(systemName: icon)
                        .fleetFont(.callout, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
#endif
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .fleetFont(.headline, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                    Text(subtitle)
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .fleetFont(.caption, weight: .semibold)
                    .foregroundStyle(FleetTheme.secondary.opacity(0.5))
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .leading)
            .fleetCard(padding: 0, cornerRadius: 16)
        }
        .accessibilityIdentifier(identifier)
    }
#endif

}
