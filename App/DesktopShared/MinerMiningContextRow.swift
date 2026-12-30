#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

/// The small amount of mining context that belongs on a fleet card.
///
/// This intentionally uses only the miner-reported pool slots. It never displays a pool URL,
/// worker name, payout address, or a guessed coin when firmware did not identify one.
struct MinerMiningContext: Equatable, Hashable, Identifiable, Sendable {
    let pool: ConfiguredMiningPool?

    static func resolve(info: MinerInfo?) -> MinerMiningContext {
        guard let info else { return MinerMiningContext(pool: nil) }
        let pools = ConfiguredMiningPool.resolve(info: info)
        if info.raw["activePoolIndex"] != nil {
            return MinerMiningContext(pool: pools.first(where: { $0.isActive == true }))
        }
        let selected =
            pools.first(where: { $0.isActive == true })
            ?? pools.first(where: { $0.role.localizedCaseInsensitiveContains("primary") })
            ?? pools.first
        return MinerMiningContext(pool: selected)
    }

    var headline: String {
        guard pool != nil else { return "Pool not reported" }
        return "\(coinLabel) · \(providerLabel)"
    }

    var coinLabel: String {
        pool?.coin?.rawValue.uppercased() ?? "Coin unknown"
    }

    var providerLabel: String {
        if let name = pool?.providerName { return name }
        switch pool?.provider {
        case .ckpool: return "CKPool"
        case .soloFury: return "SoloFury"
        case .soloPool: return "SoloPool"
        case nil: return pool == nil ? "Pool not reported" : "Pool configured"
        }
    }

    /// Activity is shown only when the firmware gave us an explicit active/fallback flag.
    var routeLabel: String {
        guard let pool else { return "Awaiting miner reading" }
        let role: String
        if pool.role.localizedCaseInsensitiveContains("primary") {
            role = "Primary"
        } else if pool.role.localizedCaseInsensitiveContains("fallback") {
            role = "Fallback"
        } else {
            role = pool.role
        }
        switch pool.isActive {
        case .some(true): return "Active · \(role)"
        case .some(false): return "Standby · \(role)"
        case nil: return role
        }
    }

    var sourceLabel: String {
        pool == nil ? "Not reported" : "Miner reported"
    }

    var symbol: String {
        guard let pool else { return "questionmark.circle" }
        switch pool.provider {
        case .ckpool: return "server.rack"
        case .soloFury: return "flame.fill"
        case .soloPool: return "bitcoinsign.circle.fill"
        case nil:
            switch pool.coin {
            case .btc, .bch, .bc2, .bch2, .dgb: return "bitcoinsign.circle.fill"
            case .xec: return "circle.grid.2x2.fill"
            case nil: return "network"
            }
        }
    }

    var id: String {
        "\(headline)|\(routeLabel)"
    }
}

struct MinerMiningContextRow: View {
    let context: MinerMiningContext
    let isLastKnown: Bool
    let market: CoinGeckoMarket?
    let identifier: String?

    init(
        context: MinerMiningContext,
        isLastKnown: Bool = false,
        market: CoinGeckoMarket? = nil,
        identifier: String? = nil
    ) {
        self.context = context
        self.isLastKnown = isLastKnown
        self.market = market
        self.identifier = identifier
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return HStack(spacing: 8) {
            DesktopReadingText(text: context.providerLabel, oneLine: true, minimumScale: 0.8,
                               identifier: identifier,
                               spokenText: "Mining context, \(context.headline), \(context.routeLabel), \(sourceLabel)",
                               exposeAsElement: true)
                .fleetFont(.caption, weight: .semibold)
                .cardRowForeground(context.pool == nil ? FleetTheme.secondary : FleetTheme.ink)
            if let coin = context.pool?.coin {
                DesktopMinerCoinIcon(coin: coin, ticker: market?.ticker ?? coin.ticker, size: 24)
                    .frame(width: 24, height: 24)
                    .desktopDecorativeArtwork()
            }
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        #else
        return HStack(alignment: .center, spacing: 8) {
            Text(context.providerLabel)
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(context.pool == nil ? FleetTheme.secondary : FleetTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let coin = context.pool?.coin {
                CoinGeckoIcon(coin: coin, fallbackTicker: market?.ticker ?? coin.ticker, size: 24)
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 4)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mining context, \(context.headline), \(context.routeLabel), \(sourceLabel)")
        .accessibilityIdentifier(identifier ?? "")
        #endif
    }

    private var sourceLabel: String {
        isLastKnown ? "Last known" : context.sourceLabel
    }
}

private extension View {
    func cardRowForeground(_ color: Color) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return foregroundColor(color)
        #else
        return foregroundStyle(color)
        #endif
    }
}
