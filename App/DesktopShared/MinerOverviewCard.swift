import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

struct MinerOverviewCard: View {
    let device: MinerDevice
    let snapshot: MinerSnapshot?
    let isDemo: Bool
    var compact = false
    var isLive = false
    var liveConnectionError: String?
    var marketData: [MiningPoolCoin: CoinGeckoMarket] = [:]
    var numberFirst = false
    /// Miner detail only. Dashboard cards keep the original compact layout when this stays false.
    var detailHero = false
    private let noticeDefaults: UserDefaults?
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var textScale
    private var usesAccessibilitySize: Bool { textScale >= 1.5 }
    @State private var statusNoticeSilenced: Bool
    #else
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    private var usesAccessibilitySize: Bool { dynamicTypeSize.isAccessibilitySize }
    @State private var statusNoticeSilenced: Bool
    #endif

    init(
        device: MinerDevice,
        snapshot: MinerSnapshot?,
        isDemo: Bool,
        compact: Bool = false,
        isLive: Bool = false,
        liveConnectionError: String? = nil,
        marketData: [MiningPoolCoin: CoinGeckoMarket] = [:],
        numberFirst: Bool = false,
        noticeDefaults: UserDefaults? = nil,
        detailHero: Bool = false
    ) {
        self.device = device
        self.snapshot = snapshot
        self.isDemo = isDemo
        self.compact = compact
        self.isLive = isLive
        self.liveConnectionError = liveConnectionError
        self.marketData = marketData
        self.numberFirst = numberFirst
        self.noticeDefaults = noticeDefaults
        self.detailHero = detailHero
        _statusNoticeSilenced = State(wrappedValue: MinerNoticeSnoozeStore.isSnoozed(for: device.id, defaults: noticeDefaults))
    }

    var isInitialLoading: Bool {
        presentationState == .loading
    }

    var presentationState: FleetMinerPresentationState {
        Self.resolvePresentation(snapshot: snapshot, isDemo: isDemo, isLive: isLive)
    }

    static func resolvePresentation(snapshot: MinerSnapshot?, isDemo: Bool, isLive: Bool) -> FleetMinerPresentationState {
        if snapshot?.info == nil, snapshot?.isReconnecting == true { return .loading }
        if MinerLoadingPolicy.shouldShowSkeleton(info: snapshot?.info, error: snapshot?.error, isDemo: isDemo) { return .loading }
        return FleetMinerPresentationState.resolve(
            isDemo: isDemo,
            hasInfo: snapshot?.info != nil,
            hasError: snapshot?.error != nil,
            isLive: isLive,
            isReconnecting: snapshot?.isReconnecting == true
        )
    }

    /// Whether the status notice row should be shown. Extracted so both renderers and the fixture
    /// suite share the exact same gate (reconnecting/error suppress it, snooze hides it).
    var showsStatusNotice: Bool {
        guard snapshot?.isReconnecting != true, snapshot?.error == nil, let info = snapshot?.info,
              let alerts = MinerReportedAlerts(info: info), !alerts.isEmpty, !statusNoticeSilenced
        else { return false }
        return true
    }

    /// The exact status notice title, matching the original three-way message.
    func statusNoticeTitle(_ info: MinerInfo) -> String {
        info.raw["isUsingFallbackStratum"]?.boolValue == true
            ? "Mining fallback · see details"
            : (info.raw["miningPaused"]?.boolValue == true
                ? "Mining paused · see details" : "Miner status notice · see details")
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        if detailHero {
            return AnyView(withSnoozeWatch(cardAccessibility(detailHeroContent)))
        }
        #endif
        let stack = VStack(alignment: .leading, spacing: numberFirst ? 6 : 10) {
            if numberFirst {
                numberFirstHeader
            } else {
                header
                hashrateRow
            }
            if let info = snapshot?.info, showsStatusNotice {
                statusNoticeRow(info)
            }
            connectionWarning
            if isInitialLoading {
                skeletonSecondaryRow
                if !compact { skeletonMetricsRow }
            } else if numberFirst {
                if let info = snapshot?.info { hardwareReadings(info, includeFan: !compact) }
                if !compact { bestSummary }
            } else {
                if !compact, let info = snapshot?.info { hardwareReadings(info) }
                if compact || bestShare != nil || bestSessionShare != nil { secondaryMetricsRow }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        #if HASHFLEET_DESKTOP_ADAPTER
        return AnyView(withSnoozeWatch(cardAccessibility(stack)))
        #else
        return withSnoozeWatch(cardAccessibility(stack))
        #endif
    }

    @ViewBuilder
    private var connectionWarning: some View {
        if let error = snapshot?.error, !isDemo, snapshot?.isReconnecting != true {
            warningLabel("Connection error: \(error)", symbol: "wifi.exclamationmark",
                         id: "dashboard.miner.error.\(device.id.uuidString)", lineLimit: 3)
        } else if liveConnectionError != nil, !isDemo, snapshot?.isReconnecting != true {
            warningLabel("Live monitoring unavailable · using HTTP refresh", symbol: "wifi.exclamationmark",
                         id: "dashboard.miner.liveError.\(device.id.uuidString)", lineLimit: nil)
        }
    }

    @ViewBuilder
    private func warningLabel(_ text: String, symbol: String, id: String, lineLimit: Int?) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        HStack(spacing: 6) {
            DesktopMinerCardGlyph(symbol: symbol).fill(FleetTheme.warning).frame(width: 13, height: 13)
            DesktopReadingText(text: text, identifier: id, exposeAsElement: true)
                .lineLimit(lineLimit)
                .fleetFont(.footnote)
                .cardForeground(FleetTheme.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
        #else
        Label(text, systemImage: symbol)
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.warning)
            .lineLimit(lineLimit)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(id)
        #endif
    }

    private func statusNoticeRow(_ info: MinerInfo) -> some View {
        let title = statusNoticeTitle(info)
        #if HASHFLEET_DESKTOP_ADAPTER
        return HStack(spacing: 6) {
            DesktopMinerCardGlyph(symbol: "exclamationmark.triangle").fill(FleetTheme.warning)
                .frame(width: 13, height: 13)
            DesktopReadingText(text: title, exposeAsElement: true)
                .lineLimit(2)
                .fleetFont(.footnote)
                .cardForeground(FleetTheme.warning)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        #else
        return Label(title, systemImage: "exclamationmark.triangle")
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.warning)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(reduceMotion ? .identity :
                .asymmetric(
                    insertion: .move(edge: .top).combined(with: .opacity),
                    removal: .scale(scale: 0.85).combined(with: .opacity)
                )
            )
        #endif
    }

    private var header: some View {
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

    private var numberFirstHeader: some View {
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

    /// Status badge, plus a Hot label when the chip is at or above the warning temperature.
    /// Offline is already shown by the badge and the connection error line, so no extra pill.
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

    private var identity: some View {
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

    private var hashrateRow: some View {
        HStack(alignment: cardBaselineAlignment) {
            reading
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardIdentifier("dashboard.hashrateRow.\(device.id.uuidString)")
    }

    @ViewBuilder
    var secondaryMetricsRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            if compact { powerSummary }
            bestSummary
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardIdentifier("dashboard.bestRow.\(device.id.uuidString)")
    }

    private var reading: some View {
        VStack(alignment: .leading, spacing: numberFirst ? 2 : 4) {
            hashrateCaption
            if isInitialLoading {
                loadingBlock(width: 96, height: 26, cornerRadius: 4, label: "Loading hashrate")
                captionText("Waiting for first reading")
            } else {
                hashrateValue
                lastKnownReadingBadge
            }
        }
    }

    private var hashrateCaption: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopReadingText(text: "Hashrate")
            .fleetFont(numberFirst ? .caption : .footnote)
            .cardForeground(FleetTheme.secondary)
        #else
        return Text("Hashrate")
            .fleetFont(numberFirst ? .caption : .footnote)
            .foregroundStyle(FleetTheme.secondary)
        #endif
    }

    private func captionText(_ text: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopReadingText(text: text)
            .fleetFont(.footnote)
            .cardForeground(FleetTheme.secondary)
        #else
        return Text(text)
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
        #endif
    }

    @ViewBuilder
    private var hashrateValue: some View {
        if let rate = snapshot?.info.flatMap({ FleetFormat.sensor($0, keys: "hashRate", "hashrate") }) {
            let value = FleetFormat.hashrate(rate)
            let unitText = FleetFormat.hashrateUnit(rate)
            FleetHorizontalFit {
                hashrateBaseline(value: value, unit: unitText, stacked: false)
            } fallback: {
                hashrateBaseline(value: value, unit: unitText, stacked: true)
            }
        } else {
            notReportedValue
        }
    }

    @ViewBuilder
    private func hashrateBaseline(value: String, unit: String, stacked: Bool) -> some View {
        if stacked {
            VStack(alignment: .leading, spacing: 4) {
                hashrateNumber(value)
                hashrateUnit(unit)
            }
        } else {
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopMinerCardBaseline(value: hashrateNumber(value), unit: hashrateUnit(unit), spacing: 6)
            #else
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                hashrateNumber(value)
                hashrateUnit(unit)
            }
            #endif
        }
    }

    private func hashrateNumber(_ value: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let rate = snapshot?.info.flatMap { FleetFormat.sensor($0, keys: "hashRate", "hashrate") }
        return DesktopReadingText(text: value, oneLine: true,
                                  spokenText: "\(value) \(rate.map(FleetFormat.hashrateUnit) ?? "")",
                                  exposeAsElement: true, rollingValue: rate)
            // WinUI's pinned font API has no rounded design or numeral-alignment setter.
            // DesktopReadingText measures the same equal-width numeric font it displays.
            .fleetFont(numberFirst ? .title3 : .title, weight: .semibold, design: .monospaced)
            .cardForeground(FleetTheme.ink)
        #else
        return Text(value)
            .fleetFont(numberFirst ? .title3 : .title, weight: .semibold,
                       design: numberFirst ? .default : .rounded)
            .monospacedDigit()
            .foregroundStyle(FleetTheme.ink)
            .fleetHeadlineNumericUpdate(value, reduceMotion: reduceMotion)
        #endif
    }

    private func hashrateUnit(_ unit: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopReadingText(text: unit)
            .fleetFont(numberFirst ? .footnote : .subheadline, weight: .medium)
            .cardForeground(FleetTheme.secondary)
            .desktopMinerCardDecoration()
        #else
        return Text(unit)
            .fleetFont(numberFirst ? .footnote : .subheadline, weight: .medium)
            .foregroundStyle(FleetTheme.secondary)
        #endif
    }

    private var notReportedValue: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopReadingText(text: "Not reported", exposeAsElement: true)
            .fleetFont(.body, weight: .semibold)
            .cardForeground(FleetTheme.ink)
        #else
        return Text("Not reported")
            .fleetFont(.body, weight: .semibold)
            .foregroundStyle(FleetTheme.ink)
        #endif
    }

    @ViewBuilder
    private var lastKnownReadingBadge: some View {
        if snapshot?.error != nil || snapshot?.isReconnecting == true, snapshot?.info != nil, !isDemo {
            #if HASHFLEET_DESKTOP_ADAPTER
            let pill = DesktopCapsuleSegment(roundLeading: true, roundTrailing: true)
            HStack(spacing: 4) {
                DesktopMinerCardGlyph(symbol: "clock.arrow.circlepath").fill(FleetTheme.secondary)
                    .frame(width: 12, height: 12)
                DesktopReadingText(text: "Last known reading", oneLine: true, exposeAsElement: true)
                    .fleetFont(.footnote, weight: .medium)
                    .cardForeground(FleetTheme.secondary)
            }
            .padding(FleetSurfaceSpacing.pill)
            .background { pill.fill(FleetTheme.secondary.opacity(0.10)) }
            #else
            Label("Last known reading", systemImage: "clock.arrow.circlepath")
                .fleetFont(.footnote, weight: .medium)
                .foregroundStyle(FleetTheme.secondary)
                .fleetPillPadding()
                .background(FleetTheme.secondary.opacity(0.10), in: Capsule())
                .accessibilityElement(children: .combine)
            #endif
        }
    }

    // MARK: - Renderer-specific helpers

    @ViewBuilder
    private func clusterLayout<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        if usesAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) { content() }
        } else {
            HStack(spacing: 6) { content() }
        }
        #else
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 6))
        layout { content() }
        #endif
    }

    private func cardAccessibility<Content: View>(_ content: Content) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopMinerCardAccessibility(content: content, hint: "Open miner details and controls")
        #else
        return content
            .accessibilityElement(children: .combine)
            .accessibilityHint("Open miner details and controls")
        #endif
    }

    private func withSnoozeWatch<Content: View>(_ content: Content) -> some View {
        content.task(id: statusNoticeSilenced) {
            statusNoticeSilenced = MinerNoticeSnoozeStore.isSnoozed(for: device.id, defaults: noticeDefaults)
            while !Task.isCancelled {
                guard let until = MinerNoticeSnoozeStore.snoozedUntil(for: device.id, defaults: noticeDefaults) else { return }
                let remaining = until.timeIntervalSinceNow
                guard remaining > 0 else {
                    revealStatusNotice()
                    return
                }
                let sleepNanoseconds = UInt64(min(remaining, 60) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: sleepNanoseconds)
                if !MinerNoticeSnoozeStore.isSnoozed(for: device.id, defaults: noticeDefaults) {
                    revealStatusNotice()
                    return
                }
            }
        }
    }

    private func revealStatusNotice() {
        #if HASHFLEET_DESKTOP_ADAPTER
        statusNoticeSilenced = false
        #else
        withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.2)) {
            statusNoticeSilenced = false
        }
        #endif
    }

    /// Only this row's non-text spacer differs. The value/unit pair has its own native baseline.
    private var cardBaselineAlignment: VerticalAlignment {
        #if HASHFLEET_DESKTOP_ADAPTER
        .bottom
        #else
        .firstTextBaseline
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    /// The Mac miner-detail top card: large hashrate, pool badge, miner art, shares,
    /// then equal Temperature and Power tiles. Missing fields stay missing.
    private var detailHeroContent: some View {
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
            title: "Temperature", symbol: "thermometer.medium", tint: FleetTheme.warning,
            reading: FleetFormat.sensor(info, keys: "temp"), unit: "\u{00B0}C", spokenUnit: "degrees Celsius",
            caption: "Chip temperature", id: "detail.hero.temperature"
        )
        let power = detailHeroCondition(
            title: "Power", symbol: "bolt.fill", tint: FleetTheme.chartThird,
            reading: FleetFormat.sensor(info, keys: "power"), unit: "W", spokenUnit: "watts",
            caption: "Total device power", id: "detail.hero.power", decimals: 1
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

    private func detailHeroCondition(title: String, symbol: String, tint: Color, reading: Double?, unit: String,
                                     spokenUnit: String, caption: String, id: String, decimals: Int = 0) -> some View {
        let display = reading.map { FleetFormat.number($0, decimals: decimals) } ?? "Not reported"
        let spokenValue = reading.map { _ in "\(display) \(spokenUnit)" } ?? "not reported"
        let sample = isDemo ? " (sample)" : ""
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                DesktopSidebarTileGlyph(symbol: symbol).fill(tint)
                    .frame(width: 16, height: 16)
                    .padding(5)
                    .background { RoundedRectangle(cornerRadius: 8).fill(tint.opacity(0.11)) }
                    .desktopDecorativeArtwork()
                DesktopReadingText(text: title)
                    .fleetFont(.caption, weight: .semibold)
                    .cardForeground(tint)
                    .desktopMinerCardDecoration()
            }
            FleetHorizontalFit {
                DesktopMinerCardBaseline(
                    value: DesktopReadingText(text: display, oneLine: true, minimumScale: 0.5,
                                              spokenText: "\(title)\(sample), \(spokenValue), \(caption)",
                                              exposeAsElement: true, rollingValue: reading)
                        .fleetFont(.title2, weight: .bold, design: .monospaced)
                        .cardForeground(FleetTheme.ink),
                    unit: DesktopReadingText(text: reading == nil ? "" : unit, oneLine: true)
                        .fleetFont(.subheadline)
                        .cardForeground(FleetTheme.secondary)
                        .desktopMinerCardDecoration(),
                    spacing: 5
                )
            } fallback: {
                VStack(alignment: .leading, spacing: 1) {
                    DesktopReadingText(text: display, oneLine: true, minimumScale: 0.5,
                                       spokenText: "\(title)\(sample), \(spokenValue), \(caption)",
                                       exposeAsElement: true, rollingValue: reading)
                        .fleetFont(.title2, weight: .bold, design: .monospaced)
                        .cardForeground(FleetTheme.ink)
                    if reading != nil {
                        DesktopReadingText(text: unit)
                            .fleetFont(.subheadline)
                            .cardForeground(FleetTheme.secondary)
                            .desktopMinerCardDecoration()
                    }
                }
            }
            DesktopReadingText(text: caption)
                .fleetFont(.caption2)
                .cardForeground(FleetTheme.secondary)
                .desktopMinerCardDecoration()
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fleetCard(padding: 14, border: tint.opacity(0.22), cornerRadius: 18)
        .fleetOverviewID(id)
    }
    #endif
}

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

private extension View {
    func cardForeground(_ color: Color) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return foregroundColor(color)
        #else
        return foregroundStyle(color)
        #endif
    }

    func cardIdentifier(_ id: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return desktopMinerCardIdentifier(id)
        #else
        return accessibilityIdentifier(id)
        #endif
    }

}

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
