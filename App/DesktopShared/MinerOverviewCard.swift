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
    var usesAccessibilitySize: Bool { textScale >= 1.5 }
    @State private var statusNoticeSilenced: Bool
    #else
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    var usesAccessibilitySize: Bool { dynamicTypeSize.isAccessibilitySize }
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
    var connectionWarning: some View {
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

    func statusNoticeRow(_ info: MinerInfo) -> some View {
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

    var reading: some View {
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

    func captionText(_ text: String) -> some View {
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

    func hashrateUnit(_ unit: String) -> some View {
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
    var lastKnownReadingBadge: some View {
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
    func clusterLayout<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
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
}

extension View {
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
