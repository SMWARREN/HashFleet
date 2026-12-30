#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension CKPoolLookupView {
    @ViewBuilder func lookupResult(_ lookup: CKPoolUserLookup, now: Date) -> some View {
        switch lookup {
        case .found(let result):
            InsightsSourceCard(title: "CKPool account", result: result, isDemo: false, now: now, symbol: "chart.bar") { value in
                if let submittedAddress {
                    Text(submittedAddress)
                        .fleetFont(.caption, design: .monospaced)
                        .lineLimit(2)
                        #if !HASHFLEET_DESKTOP_ADAPTER
                        .privacySensitive()
                        #endif
                }

                #if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopPair(minimumWidth: 240, spacing: 12) { rollingRates(value) } second: { workerShares(value) }
                #else
                FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                                     minimumColumnWidth: FleetLayout.isMac ? 240 : 320, spacing: 12) {
                    rollingRates(value)
                    workerShares(value)
                }
                #endif
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .accessibilityElement(children: .contain)
            #endif
            .accessibilityIdentifier("poolLookup.result")
        case .notFound:
            lookupNotice(
                title: "No CKPool statistics found for this address.",
                message: "This does not mean your miner or another pool is offline.",
                symbol: "magnifyingglass", tint: FleetTheme.accent, identifier: "poolLookup.notFound"
            )
        case .failed(let error):
            lookupNotice(
                title: "Lookup unavailable", message: error.localizedDescription,
                symbol: "exclamationmark.circle", tint: FleetTheme.warning, identifier: "poolLookup.error"
            )
        }
    }

    private func rollingRates(_ value: CKPoolUserStatistics) -> some View {
        resultPanel("Rolling hashrate") {
            InsightsMetricColumns(metrics: [
                .init(title: "5 minutes", value: InsightsFormat.hashrate(value.hashrate5MinutesHPS)),
                .init(title: "1 hour", value: InsightsFormat.hashrate(value.hashrate1HourHPS)),
                .init(title: "24 hours", value: InsightsFormat.hashrate(value.hashrate1DayHPS)),
                .init(title: "7 days", value: InsightsFormat.hashrate(value.hashrate7DaysHPS))
            ])
        }
    }

    private func workerShares(_ value: CKPoolUserStatistics) -> some View {
        resultPanel("Workers & shares") {
            InsightsRow("Workers", value: value.workers?.formatted() ?? "Not reported")
            InsightsRow("Pool-reported shares", value: value.shares.map { InsightsFormat.compact($0) } ?? "Not reported")
            InsightsRow("Best share", value: value.bestShare.map { InsightsFormat.compact($0) } ?? "Not reported")
            InsightsRow("Best ever", value: value.bestEver.map { InsightsFormat.compact($0) } ?? "Not reported")
            InsightsRow("Last share", value: value.lastShareAt?.formatted(date: .abbreviated, time: .standard) ?? "Not reported")
        }
    }

    private func lookupNotice(
        title: String, message: String, symbol: String, tint: Color, identifier: String
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            #if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopPoolGlyph(symbol: symbol, tint: tint)
            #else
            Image(systemName: symbol)
                .fleetFont(.title3, weight: .semibold)
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                .accessibilityHidden(true)
            #endif

            VStack(alignment: .leading, spacing: 5) {
                #if HASHFLEET_DESKTOP_ADAPTER
                let heading = Text(title)
                #else
                let heading = Text(LocalizedStringKey(title))
                #endif
                heading
                    .fleetFont(.headline, weight: .semibold)
                    .fleetOverviewID(identifier, heading: true)
                Text(message)
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .fixedSize(horizontal: false, vertical: true)
            #endif
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, border: tint.opacity(0.30), cornerRadius: 18)
    }

    private func resultPanel<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .fleetFont(.subheadline, weight: .semibold)
                .fleetOverviewID("poolLookup.panel.\(title)", heading: true)
            content()
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fleetCard(padding: 12, fill: FleetTheme.canvas, cornerRadius: 14)
        #else
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 14))
        #endif
    }
}
