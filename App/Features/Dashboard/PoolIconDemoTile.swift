import SwiftUI

struct PoolIconDemoTile: View {
    let context: MinerMiningContext
    let minerName: String
    let wide: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        Group {
            if wide {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) {
                        coinArtwork
                        identity.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: 0)
                        chevron
                    }
                    compactTile
                }
            } else {
                compactTile
            }
        }
        .frame(maxWidth: .infinity, minHeight: 112, maxHeight: .infinity, alignment: wide ? .leading : .topLeading)
        .padding(14)
        .background {
            shape.fill(FleetTheme.surface)
                .overlay {
                    shape.fill(
                        LinearGradient(colors: [coinTint.opacity(0.09), .clear],
                                       startPoint: .topLeading, endPoint: .center)
                    )
                }
        }
        .overlay {
            shape.strokeBorder(FleetTheme.separator)
                .allowsHitTesting(false)
        }
        .contentShape(shape)
    }

    private var compactTile: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                coinArtwork
                Spacer(minLength: 0)
                chevron
            }
            identity
        }
    }

    private var coinArtwork: some View {
        CoinGeckoIcon(coin: context.pool?.coin, fallbackTicker: context.coinLabel, size: 50)
            .frame(width: 58, height: 58)
            .background(
                RadialGradient(colors: [coinTint.opacity(0.26), coinTint.opacity(0.06)],
                               center: .center, startRadius: 5, endRadius: 31),
                in: Circle()
            )
            .overlay { Circle().strokeBorder(coinTint.opacity(0.32)) }
            .accessibilityHidden(true)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(FleetTheme.secondary)
            .frame(width: 24, height: 24)
            .background(FleetTheme.raised, in: Circle())
            .accessibilityHidden(true)
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 3) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    ticker
                    provider
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 2) {
                    ticker
                    provider
                }
            }
            Text(minerName)
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var ticker: some View {
        Text(context.coinLabel)
            .fleetFont(.title3, weight: .bold)
            .foregroundStyle(FleetTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var provider: some View {
        Text(context.providerLabel)
            .fleetFont(.footnote, weight: .semibold)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var coinTint: Color {
        switch context.pool?.coin {
        case .btc, .bc2: FleetWelcomeLighting.amber
        case .bch, .bch2: .mint
        case .xec: .cyan
        case .dgb: .blue
        case nil: FleetTheme.accent
        }
    }
}
