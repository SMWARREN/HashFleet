#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension NetworkInsightsView {
    func bitcoinSection(_ network: NetworkSnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopSectionLabel(title: "Bitcoin network")
            NetworkDesktopGrid(items: [
                NetworkDesktopGridItem(id: "price", content: AnyView(priceCard(network, now: now))),
                NetworkDesktopGridItem(id: "block", content: AnyView(latestBlockCard(network, now: now))),
                NetworkDesktopGridItem(id: "mining", content: AnyView(miningCard(network, now: now)))
            ], minimumWidth: 225, maximumColumns: isAccessibilityTextSize ? 1 : 3, spacing: 12)
#else
            FleetSectionLabel(title: "Bitcoin network")
            FleetMinerDetailGrid(maximumColumns: isAccessibilityTextSize ? 1 : 3,
                                 minimumColumnWidth: FleetLayout.isMac ? 225 : 145, spacing: 12) {
                priceCard(network, now: now)
                latestBlockCard(network, now: now)
                miningCard(network, now: now)
            }
#endif
        }
    }

    func mempoolSection(_ network: NetworkSnapshot, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopSectionLabel(title: "Bitcoin mempool")
            NetworkDesktopGrid(items: [
                NetworkDesktopGridItem(id: "fees", content: AnyView(mempoolFeeCard(network, now: now))),
                NetworkDesktopGridItem(id: "backlog", content: AnyView(backlogCard(network, now: now)))
            ], minimumWidth: 345, maximumColumns: isAccessibilityTextSize ? 1 : 2, spacing: 12)
#else
            FleetSectionLabel(title: "Bitcoin mempool")
            FleetMinerDetailGrid(maximumColumns: isAccessibilityTextSize ? 1 : 2,
                                 minimumColumnWidth: 345, spacing: 12) {
                mempoolFeeCard(network, now: now)
                backlogCard(network, now: now)
            }
#endif
        }
    }

    func coinNetworks(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopSectionLabel(title: "Other coin networks")
            NetworkDesktopGrid(items: [
                insights.cash.map { NetworkDesktopGridItem(id: "cash", content: AnyView(cashCard($0, now: now))) },
                insights.xec.map { NetworkDesktopGridItem(id: "xec", content: AnyView(additionalCoinCard(.xec, result: $0, now: now))) },
                insights.dgb.map { NetworkDesktopGridItem(id: "dgb", content: AnyView(additionalCoinCard(.dgb, result: $0, now: now))) }
            ].compactMap { $0 }, minimumWidth: 230, maximumColumns: isAccessibilityTextSize ? 1 : 3, spacing: 12)
#else
            FleetSectionLabel(title: "Other coin networks")
            FleetMinerDetailGrid(maximumColumns: isAccessibilityTextSize ? 1 : 3,
                                 minimumColumnWidth: 230, spacing: 12) {
                if let cash = insights.cash { cashCard(cash, now: now) }
                if let xec = insights.xec { additionalCoinCard(.xec, result: xec, now: now) }
                if let dgb = insights.dgb { additionalCoinCard(.dgb, result: dgb, now: now) }
            }
#endif
        }
    }

    func miningAndPoolSection(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopSectionLabel(title: "Mining & pool context")
            NetworkDesktopGrid(items: [
                insights.network.map { NetworkDesktopGridItem(id: "solo", content: AnyView(soloCard($0, now: now))) },
                insights.pool.map { NetworkDesktopGridItem(id: "pool", content: AnyView(poolCard($0, now: now))) }
            ].compactMap { $0 }, minimumWidth: 375, maximumColumns: isAccessibilityTextSize ? 1 : 2, spacing: 12)
#else
            FleetSectionLabel(title: "Mining & pool context")
            FleetMinerDetailGrid(maximumColumns: isAccessibilityTextSize ? 1 : 2,
                                 minimumColumnWidth: 375, spacing: 12) {
                if let network = insights.network { soloCard(network, now: now) }
                if let pool = insights.pool { poolCard(pool, now: now) }
            }
#endif
        }
    }
}
