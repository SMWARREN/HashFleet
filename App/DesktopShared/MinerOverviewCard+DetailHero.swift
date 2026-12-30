#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

#if HASHFLEET_DESKTOP_ADAPTER
extension MinerOverviewCard {
    /// The Mac miner-detail top card: large hashrate, pool badge, miner art, shares,
    /// then equal Temperature and Power tiles. Missing fields stay missing.
    var detailHeroContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            detailHeroHashrate
            if let info = snapshot?.info, showsStatusNotice {
                statusNoticeRow(info)
            }
            connectionWarning
            if isInitialLoading {
                skeletonSecondaryRow
                skeletonMetricsRow
            } else if let info = snapshot?.info {
                detailHeroConditions(info)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var detailHeroHashrate: some View {
        let info = snapshot?.info
        let rate = info.flatMap { FleetFormat.sensor($0, keys: "hashRate", "hashrate") }
        let shares = info.map(MinerShareSummary.init(info:))
        return VStack(alignment: .leading, spacing: 10) {
            detailHeroHeading(info)
            FleetHorizontalFit {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        detailHeroValue(rate)
                        detailHeroModelRow(info)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if device.kind != .xmrig, !usesAccessibilitySize {
                        DesktopBundledArtwork(resource: "LaunchMinerTransparentLight", width: 132, height: 96)
                    }
                }
            } fallback: {
                VStack(alignment: .leading, spacing: 8) {
                    detailHeroValue(rate)
                    detailHeroModelRow(info)
                    if device.kind != .xmrig {
                        DesktopBundledArtwork(resource: "LaunchMinerTransparentLight", width: 98, height: 74)
                    }
                }
            }
            if let shares, !shares.reportedMetrics.isEmpty {
                Rectangle().fill(FleetTheme.separator).frame(height: 1).desktopDecorativeArtwork()
                detailHeroShares(shares)
            }
            if isDemo || snapshot?.updatedAt != nil || snapshot?.info == nil {
                detailHeroSampleAge
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background { FleetWelcomeLighting(placement: .wideHero) }
    }

    private var detailHeroTitle: String {
        if isDemo { return "SAMPLE HASHRATE" }
        if snapshot?.error != nil { return "LAST KNOWN HASHRATE" }
        return isLive ? "LIVE HASHRATE" : "LATEST HASHRATE"
    }

    private func detailHeroHeading(_ info: MinerInfo?) -> some View {
        let context = MinerMiningContext.resolve(info: info)
        let poolTitle = context.pool == nil ? "Pool not reported" : context.providerLabel
        return FleetHorizontalFit {
            HStack(alignment: .center, spacing: 7) {
                HStack(spacing: 6) {
                    detailHeroWave(slash: false)
                    DesktopReadingText(text: detailHeroTitle, oneLine: true, minimumScale: 0.75, exposeAsElement: true)
                        .fleetFont(.caption, weight: .semibold, design: .monospaced)
                        .cardForeground(FleetTheme.accent)
                }
                .fleetOverviewID("detail.previewHashrate.heading", heading: true)
                Spacer(minLength: 6)
                detailHeroPoolBadge(context, title: poolTitle)
            }
        } fallback: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    detailHeroWave(slash: false)
                    DesktopReadingText(text: detailHeroTitle, exposeAsElement: true)
                        .fleetFont(.caption, weight: .semibold, design: .monospaced)
                        .cardForeground(FleetTheme.accent)
                }
                .fleetOverviewID("detail.previewHashrate.heading", heading: true)
                detailHeroPoolBadge(context, title: poolTitle)
            }
        }
        .fleetOverviewID("detail.poolContext")
    }

    private func detailHeroPoolBadge(_ context: MinerMiningContext, title: String) -> some View {
        let pill = DesktopCapsuleSegment(roundLeading: true, roundTrailing: true)
        return HStack(spacing: 6) {
            if let coin = context.pool?.coin {
                DesktopMinerCoinIcon(coin: coin, ticker: marketData[coin]?.ticker ?? coin.ticker, size: 18)
                    .frame(width: 18, height: 18)
                    .desktopDecorativeArtwork()
            }
            DesktopReadingText(text: title, oneLine: true, minimumScale: 0.75,
                               spokenText: "Pool, \(title)", exposeAsElement: true)
                .fleetFont(.caption, weight: .semibold)
                .cardForeground(FleetTheme.ink)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background { pill.fill(FleetTheme.ink.opacity(0.055)) }
    }

    @ViewBuilder
    private func detailHeroValue(_ rate: Double?) -> some View {
        if isInitialLoading {
            loadingBlock(width: 160, height: 48, cornerRadius: 6, label: "Loading hashrate")
            captionText("Waiting for first reading")
        } else if let rate {
            let value = FleetFormat.hashrate(rate)
            let unit = FleetFormat.hashrateUnit(rate)
            FleetHorizontalFit {
                DesktopMinerCardBaseline(
                    value: DesktopReadingText(text: value, oneLine: true, minimumScale: 0.45,
                                              spokenText: "\(value) \(unit)", exposeAsElement: true, rollingValue: rate)
                        .fleetFont(.largeTitle, weight: .bold, design: .monospaced)
                        .cardForeground(FleetTheme.ink),
                    unit: DesktopReadingText(text: unit, oneLine: true)
                        .fleetFont(.subheadline, weight: .medium)
                        .cardForeground(FleetTheme.secondary)
                        .desktopMinerCardDecoration(),
                    spacing: 8
                )
            } fallback: {
                VStack(alignment: .leading, spacing: 2) {
                    DesktopReadingText(text: value, oneLine: true, minimumScale: 0.45,
                                       spokenText: "\(value) \(unit)", exposeAsElement: true, rollingValue: rate)
                        .fleetFont(.largeTitle, weight: .bold, design: .monospaced)
                        .cardForeground(FleetTheme.ink)
                    DesktopReadingText(text: unit)
                        .fleetFont(.subheadline, weight: .medium)
                        .cardForeground(FleetTheme.secondary)
                        .desktopMinerCardDecoration()
                }
            }
            .fleetOverviewID("detail.previewHashrate")
            lastKnownReadingBadge
        } else {
            HStack(spacing: 8) {
                detailHeroWave(slash: true)
                    .padding(7)
                    .background { RoundedRectangle(cornerRadius: 9).fill(FleetTheme.raised) }
                DesktopReadingText(text: "Not reported", exposeAsElement: true)
                    .fleetFont(.title2, weight: .semibold)
                    .cardForeground(FleetTheme.ink)
            }
            .fleetOverviewID("detail.previewHashrate")
        }
    }

    @ViewBuilder
    private func detailHeroModelRow(_ info: MinerInfo?) -> some View {
        if isInitialLoading {
            loadingBlock(width: 140, height: 12, cornerRadius: 3, label: "Loading ASIC model")
        } else {
            let chip = device.kind == .xmrig ? "XMRIG CPU" : MinerCapabilityPresentation.asicDescriptor(info: info)
            let uptime = info?.raw["uptimeSeconds"]?.intValue.flatMap { $0 >= 0 ? $0 : nil }
            if chip != nil || uptime != nil {
                FleetHorizontalFit {
                    HStack(alignment: .bottom, spacing: 7) {
                        if let chip {
                            DesktopReadingText(text: chip, oneLine: true, minimumScale: 0.75, exposeAsElement: true)
                                .fleetFont(.caption2, weight: .medium, design: .monospaced)
                                .cardForeground(FleetTheme.secondary)
                        }
                        if chip != nil, uptime != nil {
                            DesktopReadingText(text: "\u{00B7}")
                                .fleetFont(.caption2, weight: .medium, design: .monospaced)
                                .cardForeground(FleetTheme.secondary)
                                .desktopMinerCardDecoration()
                        }
                        if let uptime {
                            DesktopReadingText(text: detailHeroUptime(uptime), oneLine: true, minimumScale: 0.8,
                                               identifier: "detail.uptime", exposeAsElement: true)
                                .fleetFont(.caption2, design: .monospaced)
                                .cardForeground(FleetTheme.secondary)
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                } fallback: {
                    VStack(alignment: .leading, spacing: 3) {
                        if let chip {
                            DesktopReadingText(text: chip, exposeAsElement: true)
                                .fleetFont(.caption2, weight: .medium, design: .monospaced)
                                .cardForeground(FleetTheme.secondary)
                        }
                        if let uptime {
                            DesktopReadingText(text: detailHeroUptime(uptime), identifier: "detail.uptime",
                                               exposeAsElement: true)
                                .fleetFont(.caption2, design: .monospaced)
                                .cardForeground(FleetTheme.secondary)
                        }
                    }
                }
            }
        }
    }

    private func detailHeroWave(slash: Bool) -> some View {
        DetailHeroWave(slash: slash)
            .stroke(slash ? FleetTheme.secondary : FleetTheme.accent, style: .init(width: 1.4, cap: .round, join: .round))
            .frame(width: slash ? 18 : 14, height: slash ? 18 : 14)
            .desktopDecorativeArtwork()
    }

    private func detailHeroUptime(_ seconds: Int) -> String {
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        let remainder = seconds % 60
        if days > 0 { return "Uptime \(days)d \(hours)h \(minutes)m \(remainder)s" }
        if hours > 0 { return "Uptime \(hours)h \(minutes)m \(remainder)s" }
        if minutes > 0 { return "Uptime \(minutes)m \(remainder)s" }
        return "Uptime \(remainder)s"
    }

    private struct MinerShareSummary {
        struct Metric: Identifiable {
            let id: String
            let title: String
            let value: String
        }
        let sharesAccepted: Int?
        let reportedMetrics: [Metric]
        init(info: MinerInfo) {
            let counts = MinerDiagnosticsModel(info: info).hashrate
            sharesAccepted = counts.sharesAccepted
            var metrics = [Metric]()
            if let accepted = counts.sharesAccepted {
                metrics.append(.init(id: "accepted", title: "Accepted", value: String(accepted)))
            }
            if let rejected = counts.sharesRejected {
                metrics.append(.init(id: "rejected", title: "Rejected", value: String(rejected)))
            }
            if let percentage = counts.rejectedSharePercentage {
                metrics.append(.init(id: "rejectedPercentage", title: "Rejected share rate", value: String(format: "%.2f%%", percentage)))
            }
            reportedMetrics = metrics
        }
    }

    private func detailHeroShares(_ shares: MinerShareSummary) -> some View {
        let metrics = Array(shares.reportedMetrics.prefix(3))
        return FleetHorizontalFit {
            HStack(alignment: .top, spacing: 12) {
                ForEach(metrics, id: \.id) { metric in
                    detailHeroShare(metric, accepted: shares.sharesAccepted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } fallback: {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(metrics, id: \.id) { metric in
                    detailHeroShare(metric, accepted: shares.sharesAccepted)
                }
            }
        }
    }

    private func detailHeroShare(_ metric: MinerShareSummary.Metric, accepted: Int?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            DesktopReadingText(text: metric.title)
                .fleetFont(.caption2)
                .cardForeground(FleetTheme.secondary)
                .desktopMinerCardDecoration()
            DesktopReadingText(text: metric.value, spokenText: "\(metric.title), \(metric.value)",
                               exposeAsElement: true,
                               rollingValue: metric.id == "accepted" ? accepted.map(Double.init) : nil)
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .cardForeground(FleetTheme.ink)
        }
        .fixedSize(horizontal: false, vertical: true)
        .fleetOverviewID("detail.shares.\(metric.id)")
    }

    private var detailHeroSampleAge: some View {
        let text: String
        let spoken: String
        if isDemo, snapshot?.updatedAt != nil {
            text = "Sampled reading"
            spoken = "Sampled reading"
        } else if isLive, snapshot?.info != nil, snapshot?.error == nil {
            text = "Live now"
            spoken = "Live now"
        } else if let freshness = MinerSnapshotFreshness(updatedAt: snapshot?.updatedAt) {
            text = isDemo ? "Sampled reading" : freshness.summary
            spoken = isDemo ? "Sampled reading" : freshness.accessibilityLabel
        } else {
            text = "No reading recorded yet"
            spoken = "No reading recorded yet"
        }
        return DesktopReadingText(text: text, oneLine: true, spokenText: spoken, exposeAsElement: true)
            .fleetFont(.caption2)
            .cardForeground(FleetTheme.secondary)
            .fleetOverviewID("detail.sampleAge")
    }

    private func detailHeroConditions(_ info: MinerInfo) -> some View {
        let temperature = detailHeroCondition(
            .init(title: "Temperature", symbol: "thermometer.medium", tint: FleetTheme.warning,
                  reading: FleetFormat.sensor(info, keys: "temp"), unit: "\u{00B0}C",
                  spokenUnit: "degrees Celsius", caption: "Chip temperature", id: "detail.hero.temperature")
        )
        let power = detailHeroCondition(
            .init(title: "Power", symbol: "bolt.fill", tint: FleetTheme.chartThird,
                  reading: FleetFormat.sensor(info, keys: "power"), unit: "W", spokenUnit: "watts",
                  caption: "Total device power", id: "detail.hero.power", decimals: 1)
        )
        return FleetHorizontalFit {
            HStack(alignment: .top, spacing: 12) {
                temperature.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                power.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .fixedSize(horizontal: false, vertical: true)
        } fallback: {
            VStack(alignment: .leading, spacing: 10) {
                temperature
                power
            }
        }
    }

    private struct HeroCondition {
        let title: String
        let symbol: String
        let tint: Color
        let reading: Double?
        let unit: String
        let spokenUnit: String
        let caption: String
        let id: String
        var decimals = 0
    }

    private func detailHeroCondition(_ condition: HeroCondition) -> some View {
        let display = condition.reading.map { FleetFormat.number($0, decimals: condition.decimals) } ?? "Not reported"
        let spokenValue = condition.reading.map { _ in "\(display) \(condition.spokenUnit)" } ?? "not reported"
        let sample = isDemo ? " (sample)" : ""
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                DesktopSidebarTileGlyph(symbol: condition.symbol).fill(condition.tint)
                    .frame(width: 16, height: 16)
                    .padding(5)
                    .background { RoundedRectangle(cornerRadius: 8).fill(condition.tint.opacity(0.11)) }
                    .desktopDecorativeArtwork()
                DesktopReadingText(text: condition.title)
                    .fleetFont(.caption, weight: .semibold)
                    .cardForeground(condition.tint)
                    .desktopMinerCardDecoration()
            }
            FleetHorizontalFit {
                DesktopMinerCardBaseline(
                    value: DesktopReadingText(text: display, oneLine: true, minimumScale: 0.5,
                                              spokenText: "\(condition.title)\(sample), \(spokenValue), \(condition.caption)",
                                              exposeAsElement: true, rollingValue: condition.reading)
                        .fleetFont(.title2, weight: .bold, design: .monospaced)
                        .cardForeground(FleetTheme.ink),
                    unit: DesktopReadingText(text: condition.reading == nil ? "" : condition.unit, oneLine: true)
                        .fleetFont(.subheadline)
                        .cardForeground(FleetTheme.secondary)
                        .desktopMinerCardDecoration(),
                    spacing: 5
                )
            } fallback: {
                VStack(alignment: .leading, spacing: 1) {
                    DesktopReadingText(text: display, oneLine: true, minimumScale: 0.5,
                                       spokenText: "\(condition.title)\(sample), \(spokenValue), \(condition.caption)",
                                       exposeAsElement: true, rollingValue: condition.reading)
                        .fleetFont(.title2, weight: .bold, design: .monospaced)
                        .cardForeground(FleetTheme.ink)
                    if condition.reading != nil {
                        DesktopReadingText(text: condition.unit)
                            .fleetFont(.subheadline)
                            .cardForeground(FleetTheme.secondary)
                            .desktopMinerCardDecoration()
                    }
                }
            }
            DesktopReadingText(text: condition.caption)
                .fleetFont(.caption2)
                .cardForeground(FleetTheme.secondary)
                .desktopMinerCardDecoration()
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fleetCard(padding: 14, border: condition.tint.opacity(0.22), cornerRadius: 18)
        .fleetOverviewID(condition.id)
    }
}
#endif

#if HASHFLEET_DESKTOP_ADAPTER
/// Local stand-in for the Mac hero's waveform. The shared card glyph file is not this lane.
private struct DetailHeroWave: Shape {
    let slash: Bool

    func path(in rect: Path.Rect) -> Path {
        func p(_ x: Double, _ y: Double) -> SIMD2<Double> {
            SIMD2(rect.x + rect.width * x, rect.y + rect.height * y)
        }
        var path = Path().move(to: p(0.04, 0.5)).addLine(to: p(0.18, 0.5))
            .addLine(to: p(0.30, 0.18)).addLine(to: p(0.46, 0.82))
        if slash {
            return path.addLine(to: p(0.56, 0.38)).move(to: p(0.16, 0.86)).addLine(to: p(0.84, 0.14))
        }
        return path.addLine(to: p(0.60, 0.28)).addLine(to: p(0.74, 0.70))
            .addLine(to: p(0.84, 0.5)).addLine(to: p(0.96, 0.5))
    }
}
#endif
