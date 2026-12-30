#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

struct InsightsSourceCard<Value: Sendable, Content: View>: View {
    let title: String
    let result: MiningDataResult<Value>
    let isDemo: Bool
    let now: Date
    var symbol: String?
    var coin: MiningPoolCoin?
    @ViewBuilder var content: (Value) -> Content

    private var hasIcon: Bool { symbol != nil || coin != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if hasIcon {
                HStack(spacing: 8) {
                    if let coin {
#if HASHFLEET_DESKTOP_ADAPTER
                        NetworkDesktopCoinIcon(ticker: coin.ticker, size: 40)
#else
                        CoinGeckoIcon(coin: coin, fallbackTicker: coin.ticker, size: 40)
#endif
                    } else if let symbol {
#if HASHFLEET_DESKTOP_ADAPTER
                        NetworkDesktopSymbol(name: symbol, size: 16)
#else
                        Image(systemName: symbol)
                            .fleetFont(.caption, weight: .semibold)
                            .foregroundStyle(FleetTheme.accent)
                            .frame(width: 26, height: 26)
                            .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 7))
                            .accessibilityHidden(true)
#endif
                    }
                    if let coin {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title).fleetFont(.headline, weight: .semibold)
                            Text(coin.ticker)
                                .fleetFont(.caption, weight: .semibold)
                                .foregroundStyle(FleetTheme.secondary)
                        }
#if !HASHFLEET_DESKTOP_ADAPTER
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
#endif
                    } else {
                        Text(title)
                            .fleetFont(.subheadline, weight: .semibold)
#if !HASHFLEET_DESKTOP_ADAPTER
                            .accessibilityAddTraits(.isHeader)
#endif
                    }
                }
            } else {
#if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopSectionLabel(title: title)
#else
                FleetSectionLabel(title: title)
#endif
            }
            if let value = result.value {
                content(value)
            } else {
#if HASHFLEET_DESKTOP_ADAPTER
                NetworkDesktopLabel(title: "Unavailable", symbol: "exclamationmark.circle")
                    .foregroundColor(FleetTheme.warning)
#else
                Label("Unavailable", systemImage: "exclamationmark.circle").foregroundStyle(FleetTheme.warning)
#endif
                Text(result.error?.localizedDescription ?? "No recognized data returned.")
                    .fleetFont(.callout).foregroundStyle(FleetTheme.secondary)
            }
            if hasIcon {
                Spacer(minLength: 0)
            }
            if isDemo {
                Text("Sample data · not live")
                    .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            } else {
#if HASHFLEET_DESKTOP_ADAPTER
                VStack(alignment: .leading, spacing: 4) {
                    let statusPrefix = result.error != nil || result.value == nil
                        ? "Failed attempt · "
                        : (ChainObservation.isFresh(result, now: now) ? "" : "Stale · ")
                    Text("\(statusPrefix)Fetched \(result.fetchedAt.formatted(date: .abbreviated, time: .standard))")
                        .fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                    NetworkDesktopSourceLink(label: "Source: \(result.sourceURL.host ?? "Public API")",
                                             source: result.sourceURL.absoluteString)
                    if let date = result.sourceTimestamp {
                        Text("Source time: \(date.formatted(date: .abbreviated, time: .standard))")
                            .fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                    }
                }
#else
                let layout = hasIcon
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                layout {
                    let statusPrefix = (result.error != nil || result.value == nil ? "Failed attempt · "
                        : (ChainObservation.isFresh(result, now: now) ? "" : "Stale · "))
                    Text("\(statusPrefix)Fetched \(result.fetchedAt.formatted(date: .abbreviated, time: .standard))")
                        .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)

                    if !hasIcon {
                        Spacer(minLength: 8)
                    }

                    BrowserLink(
                        label: "Source: \(result.sourceURL.host ?? "Public API")",
                        rawValue: result.sourceURL.absoluteString,
                        font: .caption,
                        alignment: hasIcon ? .leading : .trailing
                    )
                }
                if let date = result.sourceTimestamp {
                    Text("Source time: \(date.formatted(date: .abbreviated, time: .standard))")
                        .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
                }
#endif
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .fleetCard(padding: hasIcon ? 16 : 20, cornerRadius: hasIcon ? 18 : 24)
    }
}

/// Headline figures laid out in columns, matching the approved network board. Each column
/// keeps the same title/value pair a row would read out, so nothing is lost to VoiceOver.
struct InsightsMetricColumns: View {
    struct Metric: Identifiable {
        let title: String
        let value: String
        /// Rendered smaller beside the value so long units never push the figure onto
        /// its own wrapped line. Read back as part of the same accessibility label.
        var unit: String?
        var caption: String?
        var id: String { title }

        var spokenValue: String {
            [value, unit].compactMap { $0 }.joined(separator: " ")
        }
    }

    let metrics: [Metric]
#if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var desktopTextScale
#else
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
#endif

    var body: some View {
        if isAccessibilityTextSize {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(metrics) { InsightsRow($0.title, value: $0.spokenValue) }
            }
        } else {
#if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopGrid(items: metrics.map { metric in
                NetworkDesktopGridItem(id: metric.id, content: AnyView(metricCell(metric)))
            }, minimumWidth: 94, maximumColumns: 4, spacing: 10)
#else
            FleetMinerDetailGrid(maximumColumns: 4, minimumColumnWidth: 94, spacing: 10) {
                ForEach(metrics) { metric in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(metric.title)
                            .fleetFont(.caption)
                            .foregroundStyle(FleetTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(metric.value)
                                .fleetFont(.title3, weight: .semibold, design: .rounded)
                                .monospacedDigit()
                                .foregroundStyle(FleetTheme.ink)
                                .minimumScaleFactor(0.5)
                                .lineLimit(1)
                            if let unit = metric.unit {
                                Text(unit)
                                    .fleetFont(.caption2)
                                    .foregroundStyle(FleetTheme.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                        }
                        if let caption = metric.caption {
                            Text(caption)
                                .fleetFont(.caption2)
                                .foregroundStyle(FleetTheme.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // Report as one static text so the pair reads exactly like the row it replaces.
                    .accessibilityRepresentation { Text("\(metric.title), \(metric.spokenValue)") }
                }
            }
#endif
        }
    }

    private var isAccessibilityTextSize: Bool {
#if HASHFLEET_DESKTOP_ADAPTER
        desktopTextScale >= FleetTypography.expandedTextScale
#else
        dynamicTypeSize.isAccessibilitySize
#endif
    }

    @ViewBuilder private func metricCell(_ metric: Metric) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(metric.title).fleetFont(.caption).foregroundColor(FleetTheme.secondary)
            HStack(spacing: 3) {
                Text(metric.value).fleetFont(.title3, weight: .semibold)
                if let unit = metric.unit { Text(unit).fleetFont(.caption2).foregroundColor(FleetTheme.secondary) }
            }
            if let caption = metric.caption {
                Text(caption).fleetFont(.caption2).foregroundColor(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("insights.metric.\(metric.id)")
        .accessibilityLabel("\(metric.title), \(metric.spokenValue)")
    }
}

struct InsightsRow: View {
    let title: String
    let value: String
#if HASHFLEET_DESKTOP_ADAPTER
    private var reduceMotion: Bool { false }
#else
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
#endif
    init(_ title: String, value: String) { self.title = title; self.value = value }
    var body: some View {
#if HASHFLEET_DESKTOP_ADAPTER
        NetworkDesktopMetricRow(title: title, value: value)
            .accessibilityIdentifier("insights.row.\(title)")
#else
        LabeledContent(title) {
            Text(value)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .fleetNumericUpdate(value, reduceMotion: reduceMotion)
        }
        .accessibilityElement(children: .combine)
#endif
    }
}
