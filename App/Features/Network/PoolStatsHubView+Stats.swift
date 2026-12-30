#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension PoolStatsHubView {
    func statsPanel<Content: View>(
        _ title: String, symbol: String, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                #if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopSymbol(name: symbol, size: 16).foregroundColor(FleetTheme.accent)
                #else
                Image(systemName: symbol)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .accessibilityHidden(true)
                #endif
                Text(title)
                    .fleetFont(.subheadline, weight: .semibold)
                    .fleetOverviewID("poolHub.panel.\(title)", heading: true)
            }
            content()
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, fill: FleetTheme.canvas, border: FleetTheme.controlBorder.opacity(0.45), cornerRadius: 14)
        #else
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(FleetTheme.controlBorder.opacity(0.45))
                .allowsHitTesting(false)
        }
        #endif
    }

    func ratePair(hour: Double?, day: Double?) -> some View {
        InsightsMetricColumns(metrics: [
            .init(title: "1 hour", value: InsightsFormat.hashrate(hour)),
            .init(title: "24 hours", value: InsightsFormat.hashrate(day))
        ])
    }

    func retrievalTime(_ date: Date) -> some View {
        Text("Fetched \(date.formatted(date: .abbreviated, time: .shortened))")
            .fleetFont(.caption2)
            .foregroundStyle(FleetTheme.secondary)
    }

    @ViewBuilder func poolStatsSection(pKey: PoolKey) -> some View {
        if let pResult = store.poolStats[pKey] {
            if let stats = pResult.value {
                ratePair(hour: stats.hashRate1hrHPS, day: stats.hashRate1dHPS)
                VStack(spacing: 5) {
                    if let users = stats.users {
                        InsightsRow("Pool users", value: users.formatted())
                    }
                    if let workers = stats.workers {
                        InsightsRow("Pool workers", value: workers.formatted())
                    }
                    if let best = stats.bestShare {
                        InsightsRow("Best pool share", value: InsightsFormat.compact(best))
                    }
                }
                .fleetFont(.caption)
                if !fleet.isDemo { retrievalTime(pResult.fetchedAt) }
            } else if let error = pResult.error {
                resultNotice(title: "Pool status unavailable", message: error.localizedDescription,
                             symbol: "exclamationmark.circle", tint: FleetTheme.warning,
                             identifier: "poolHub.poolUnavailable")
            }
        } else if store.isRefreshing {
            HStack(spacing: 8) {
                loadingSpinner
                Text("Loading pool statistics").fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            }
            .accessibilityIdentifier("poolHub.loading")
        } else {
            Text("Waiting for a pool snapshot.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
    }

    // MARK: - Account Stats Section

    @ViewBuilder func accountStatsSection(aKey: AccountKey) -> some View {
        if let aResult = store.accountStats[aKey] {
            switch aResult {
            case .found(let dataResult):
                accountFoundContent(dataResult)
            case .notFound:
                resultNotice(message: "No pool account statistics recorded for this address yet.",
                             symbol: "tray", tint: FleetTheme.accent, identifier: "poolHub.accountUnrecorded")
            case .failed(let error):
                accountUnavailableLabel(error)
            }
        } else if store.isRefreshing {
            HStack(spacing: 8) {
                loadingSpinner
                Text("Loading account statistics").fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            }
        } else {
            Text("Waiting for account statistics.")
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
        }
    }

    @ViewBuilder private func accountFoundContent(
        _ dataResult: MiningDataResult<ConnectedAccountStats>
    ) -> some View {
        if let value = dataResult.value {
            accountStatsRows(value)
            if !fleet.isDemo { retrievalTime(dataResult.fetchedAt) }
        } else if let error = dataResult.error {
            accountUnavailableLabel(error)
        }
    }

    private func accountUnavailableLabel(_ error: Error) -> some View {
        resultNotice(message: "Account unavailable: \(error.localizedDescription)",
                     symbol: "exclamationmark.circle", tint: FleetTheme.warning, identifier: "poolHub.accountUnavailable")
    }

    @ViewBuilder private var loadingSpinner: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        ProgressView()
        #else
        ProgressView().controlSize(.small)
        #endif
    }

    private func resultNotice(title: String? = nil, message: String, symbol: String,
                              tint: Color, identifier: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            #if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopSymbol(name: symbol, size: 16).foregroundColor(tint)
            #else
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            #endif
            VStack(alignment: .leading, spacing: 4) {
                if let title {
                    Text(title)
                        .fleetFont(.caption, weight: .semibold)
                        .accessibilityIdentifier("\(identifier).title")
                }
                Text(message)
                    .fleetFont(.caption)
                    .foregroundStyle(title == nil ? FleetTheme.ink : FleetTheme.secondary)
                    .accessibilityIdentifier(identifier)
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .fixedSize(horizontal: false, vertical: true)
            #endif
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fleetCard(padding: 10, fill: FleetTheme.raised,
                   border: tint.opacity(0.32), cornerRadius: 10)
    }

    @ViewBuilder private func accountStatsRows(_ value: ConnectedAccountStats) -> some View {
        ratePair(hour: value.hashRate1hrHPS, day: value.hashRate1dHPS)
        if let workers = value.workersCount {
            InsightsRow("Account workers", value: workers.formatted())
                .fleetFont(.caption)
        }
        if value.shares != nil || value.bestShare != nil || value.bestEver != nil || value.lastShare != nil {
            PoolShareHistory(stats: value)
        }
    }

    // MARK: - Provider Link

    @ViewBuilder func providerLink(provider: MiningPoolProvider) -> some View {
        let (label, urlString): (String, String) = switch provider {
        case .ckpool: ("CKPool", "https://solo.ckpool.org/")
        case .soloFury: ("SoloFury", "https://solofury.com/")
        case .soloPool: ("SoloPool", "https://dgb-sha.solopool.org/")
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        if externalDataEnabled && !fleet.isDemo {
            NetworkDesktopProviderLink(title: "\(label) website", address: urlString,
                                       identifier: "poolHub.link.\(provider.rawValue)")
        } else {
            Text("\(label) website").fleetFont(.caption).foregroundColor(FleetTheme.secondary)
        }
        #else
        BrowserLink(
            label: "\(label) website",
            rawValue: urlString,
            identifier: "poolHub.link.\(provider.rawValue)",
            font: .caption
        )
        #endif
    }
}
