#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension MinerOverviewCard {
    var header: some View {
        HStack(alignment: .top, spacing: 12) {
            FleetHorizontalFit {
                HStack(alignment: .top, spacing: 8) {
                    identity.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 4)
                    statusCluster.fixedSize(horizontal: true, vertical: false)
                }
            } fallback: {
                VStack(alignment: .leading, spacing: 6) {
                    identity
                    statusCluster
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            chevron(topPad: 3)
        }
    }

    var numberFirstHeader: some View {
        HStack(alignment: .top, spacing: 10) {
            FleetHorizontalFit {
                numberFirstHeaderRow
            } fallback: {
                VStack(alignment: .leading, spacing: 8) {
                    numberFirstIdentity
                    reading
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            chevron(topPad: 4)
        }
        .frame(minHeight: 44, alignment: .topLeading)
    }

    @ViewBuilder
    private var numberFirstHeaderRow: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        // FleetHorizontalFit measures the scaled labels and already stacks when needed.
        inlineNumberFirstHeader
        #else
        if !usesAccessibilitySize {
            inlineNumberFirstHeader
        } else {
            VStack(alignment: .leading, spacing: 8) {
                numberFirstIdentity
                reading
            }
        }
        #endif
    }

    private var inlineNumberFirstHeader: some View {
        HStack(alignment: .top, spacing: 10) {
            numberFirstIdentity.fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 0)
            reading.fixedSize(horizontal: true, vertical: false)
        }
    }

    private func chevron(topPad: CGFloat) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopMinerCardGlyph(symbol: "chevron.forward").fill(FleetTheme.secondary)
            .frame(width: 10, height: 14)
            .padding(.top, Int(topPad))
            .desktopDecorativeArtwork()
        #else
        return Image(systemName: "chevron.forward")
            .fleetFont(.subheadline, weight: .semibold)
            .foregroundStyle(FleetTheme.secondary)
            .padding(.top, topPad)
            .accessibilityHidden(true)
        #endif
    }

    private var numberFirstIdentity: some View {
        VStack(alignment: .leading, spacing: 4) {
            identity
            statusCluster
        }
    }

    private var statusCluster: some View {
        let hot = MinerSidebarAttention.hotOnly(
            state: presentationState,
            temperature: snapshot?.info.flatMap { FleetFormat.sensor($0, keys: "temp") }
        )
        return clusterLayout {
            statusBadge
                .cardIdentifier("dashboard.card.status.\(device.id.uuidString)")
            if let hot {
                hotLabel(hot)
            }
        }
    }

    @ViewBuilder
    private func hotLabel(_ hot: MinerSidebarAttention) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        HStack(spacing: 4) {
            DesktopMinerCardGlyph(symbol: hot.systemImage).fill(FleetTheme.warning).frame(width: 12, height: 12)
            DesktopReadingText(text: hot.text, oneLine: true,
                               identifier: "dashboard.card.hot.\(device.id.uuidString)",
                               spokenText: hot.accessibilityLabel, exposeAsElement: true)
                .fleetFont(.footnote, weight: .semibold)
                .cardForeground(FleetTheme.warning)
        }
        #else
        Label(hot.text, systemImage: hot.systemImage)
            .fleetFont(.footnote, weight: .semibold)
            .foregroundStyle(FleetTheme.warning)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(hot.accessibilityLabel)
            .accessibilityIdentifier("dashboard.card.hot.\(device.id.uuidString)")
        #endif
    }

    var identity: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 7) {
                    nameText
                    if let coin = MinerMiningContext.resolve(info: snapshot?.info).pool?.coin {
                        coinIcon(coin)
                    }
                }
                if !compact && !numberFirst {
                    asicModel
                }
            }
        }
    }

    private var nameText: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopReadingText(text: device.name, exposeAsElement: true)
            .fleetFont(numberFirst ? .subheadline : .title3, weight: .semibold)
            .cardForeground(FleetTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
        #else
        return Text(device.name)
            .fleetFont(numberFirst ? .subheadline : .title3, weight: .semibold)
            .foregroundStyle(FleetTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
        #endif
    }

    @ViewBuilder
    private var asicModel: some View {
        if isInitialLoading {
            loadingBlock(width: 72, height: 12, cornerRadius: 3, label: "Loading ASIC model")
        } else {
            let text = snapshot?.info?.asicModel ?? "ASIC not reported"
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopReadingText(text: text, exposeAsElement: true)
                .fleetFont(.footnote)
                .cardForeground(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            #else
            Text(text)
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            #endif
        }
    }

    private func coinIcon(_ coin: MiningPoolCoin) -> some View {
        let ticker = marketData[coin]?.ticker ?? coin.ticker
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopMinerCoinIcon(coin: coin, ticker: ticker, size: 22)
            .frame(width: 22, height: 22)
            .cardIdentifier("dashboard.miner.coin.\(device.id.uuidString)")
        #else
        return CoinGeckoIcon(coin: coin, fallbackTicker: ticker, size: 22)
            .frame(width: 22, height: 22)
            .accessibilityLabel("\(ticker) coin")
            .accessibilityIdentifier("dashboard.miner.coin.\(device.id.uuidString)")
        #endif
    }
}
