import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

struct FleetHeroCard: View {
    let hashrate: FleetMetricTotal
    /// The proposal shows total draw beside the miner count. It repeats the same reading as the
    /// Total power card rather than deriving a new number, and it stays hidden when unreported.
    let power: FleetMetricTotal
    let onlineCount: Int
    let deviceCount: Int
    let isDemo: Bool
    let isRefreshing: Bool
    let isInitialLoading: Bool
    let realtimeMonitoring: Bool
    let liveConnectionCount: Int
    let liveFallbackCount: Int
    var sourceTitle: String = "SHA-256"
    var compact: Bool = false
    var numberFirst: Bool = false
    var adaptiveSurface = false
    var fillsRow = false
    #if HASHFLEET_DESKTOP_ADAPTER
    private let valueSize = 38.0
    private let numberFirstSize = 44.0
    @Environment(\.desktopTextScale) private var textScale
    #else
    @ScaledMetric(relativeTo: .title2) private var valueSize = 38.0
    @ScaledMetric(relativeTo: .largeTitle) private var numberFirstSize = 44.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var usesAccessibilitySize: Bool { dynamicTypeSize.isAccessibilitySize }
    #endif

    private var secondaryInk: Color { adaptiveSurface ? FleetTheme.secondary : FleetTheme.panelSecondary }
    private var headingInk: Color { adaptiveSurface ? FleetTheme.accent : FleetTheme.panelAccent }

    var body: some View {
        if adaptiveSurface {
            adaptiveContent
        } else if numberFirst {
            numberFirstContent
        } else {
            panelContent
        }
    }

    private var adaptiveContent: some View {
        let content = VStack(alignment: .leading, spacing: 10) {
            heroHeading
            rateNote(ink: secondaryInk)
            Divider().heroDecorative()
            FleetHorizontalFit {
                HStack(spacing: 16) {
                    fleetStatus(keepsTextTogether: true)
                    powerStatus
                }
                .fixedSize(horizontal: true, vertical: false)
            } fallback: {
                VStack(alignment: .leading, spacing: 6) {
                    fleetStatus()
                    powerStatus
                }
            }
            .heroForeground(secondaryInk)
        }
        .heroForeground(FleetTheme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(compact ? 16 : 20)
        .frame(maxHeight: fillsRow ? .infinity : nil)
        #if HASHFLEET_DESKTOP_ADAPTER
        return content.background { FleetWelcomeLighting(placement: .wideHero) }
        #else
        let shape = RoundedRectangle(cornerRadius: FleetWelcomeLighting.heroCornerRadius)
        return content.background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay {
            shape.strokeBorder(
                LinearGradient(colors: FleetWelcomeLighting.heroBorderColors,
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .allowsHitTesting(false)
        }
        #endif
    }

    private var numberFirstContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            heroHeading
            rateNote(ink: FleetTheme.panelSecondary)
            FleetHorizontalFit {
                HStack(spacing: 10) {
                    sourceLabel
                    powerStatus
                }
                .fixedSize(horizontal: true, vertical: false)
            } fallback: {
                VStack(alignment: .leading, spacing: 6) {
                    sourceLabel
                    powerStatus
                }
            }
            .heroForeground(FleetTheme.panelSecondary)
        }
        .heroForeground(FleetTheme.panelInk)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: compact ? 14 : 18, fill: FleetTheme.charcoal, border: .clear)
    }

    private var panelContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            heroHeading
            if !isInitialLoading { rateNote(ink: FleetTheme.panelSecondary) }
            Rectangle()
                .fill(FleetTheme.panelSecondary.opacity(0.35))
                .frame(height: 1)
                .heroDecorative()
            FleetHorizontalFit {
                HStack(spacing: 12) {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    // Measure the complete labels, not a spacer's share of an ideal-width row.
                    fleetStatus(keepsTextTogether: true)
                    powerStatus.fixedSize(horizontal: true, vertical: false)
                    refreshStatus.fixedSize(horizontal: true, vertical: false)
                    #else
                    fleetStatus()
                    powerStatus
                    Spacer(minLength: 0)
                    refreshStatus
                    #endif
                }
                .fixedSize(horizontal: true, vertical: false)
            } fallback: {
                VStack(alignment: .leading, spacing: 6) {
                    FleetHorizontalFit {
                        HStack(spacing: 12) {
                            #if HASHFLEET_DESKTOP_ADAPTER
                            fleetStatus(keepsTextTogether: true)
                            powerStatus.fixedSize(horizontal: true, vertical: false)
                            #else
                            fleetStatus()
                            powerStatus
                            #endif
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    } fallback: {
                        VStack(alignment: .leading, spacing: 6) {
                            fleetStatus()
                            powerStatus
                        }
                    }
                    refreshStatus
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .heroForeground(FleetTheme.panelInk)
        .fleetCard(padding: compact ? 16 : 18,
                   fill: FleetTheme.charcoal, border: .clear)
    }

    private var heroHeading: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        // The numbers take priority, but large text alone does not mean the artwork cannot fit.
        FleetHorizontalFit {
            HStack(alignment: adaptiveSurface ? .center : .top, spacing: 8) {
                headline.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                artwork
            }
        } fallback: {
            headline
        }
        #else
        HStack(alignment: adaptiveSurface ? .center : .top, spacing: 8) {
            headline
            if !usesAccessibilitySize {
                Spacer(minLength: 0)
                artwork
            }
        }
        #endif
    }

    private var artwork: some View {
        let size = adaptiveSurface ? CGSize(width: compact ? 112 : 140, height: compact ? 75 : 94)
            : CGSize(width: 72, height: 50)
        let crop: CGFloat = adaptiveSurface ? 5 : 0
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopFleetLoadAnimatedArt(size: size, verticalCrop: crop,
                                           accessibilityIdentifier: "dashboard.fleetArtwork")
        #else
        return FleetLoadAnimatedArt(loop: .fleetCluster, size: size, verticalCrop: crop,
                                    accessibilityIdentifier: "dashboard.fleetArtwork")
        #endif
    }

    @ViewBuilder
    private func rateNote(ink: Color) -> some View {
        if let note = FleetReadingCaption.hashrate(hashrate) {
            heroText(note, id: "dashboard.fleetHashrateNote")
                .fleetFont(.footnote)
                .heroForeground(ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: numberFirst ? 2 : 4) {
            Text(isDemo && (adaptiveSurface || !numberFirst) ? "Sample fleet hashrate" : "Fleet hashrate")
                .heroHeadingTrait()
                .fleetFont(numberFirst ? .subheadline : .headline, weight: numberFirst ? .semibold : nil)
                .heroForeground(headingInk)
                .fixedSize(horizontal: false, vertical: true)
            if adaptiveSurface || !numberFirst { sourceLabel }
            headlineRate
        }
    }

    private var headlineRate: some View {
        let fit = FleetHorizontalFit {
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopHeroBaseline(value: rateValue, unit: rateUnit)
            #else
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                rateValue
                rateUnit
            }
            #endif
        } fallback: {
            VStack(alignment: .leading, spacing: 4) {
                rateValue
                rateUnit
            }
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        return fit  // The value leaf carries the combined name, with the separate unit kept decorative.
        #else
        return fit.accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibleRate)
            .accessibilityIdentifier("dashboard.fleetHashrate")
        #endif
    }

    private var sourceLabel: some View {
        heroText(sourceTitle, id: "dashboard.hashrateSource")
            .fleetFont(numberFirst ? .caption : .footnote, weight: .medium)
            .heroForeground(secondaryInk)
    }

    /// A subtotal must never look like a whole-fleet reading, and no reading must never look like
    /// a zero-hashrate fleet. Both cases are stated in words rather than shown as a bare number.
    private var accessibleRate: String {
        if isInitialLoading { return "Loading fleet hashrate" }
        guard hashrate.hasReading else {
            return "Fleet hashrate, not reported\(isDemo ? ", simulated" : "")"
        }
        let base =
            "Fleet hashrate, \(FleetFormat.hashrate(hashrate.value)) \(FleetFormat.hashrateUnit(hashrate.value))"
        let scope =
            hashrate.isPartial ? ", subtotal from \(hashrate.reporting) of \(hashrate.online) online miners" : ""
        return base + ", \(sourceTitle)" + scope + (isDemo ? ", simulated" : "")
    }

    @ViewBuilder
    private var rateValue: some View {
        if isInitialLoading {
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopHeroLoading(width: 132, height: min(valueSize, 90) * 1.2,
                               label: accessibleRate, tint: FleetTheme.panelSecondary)
            #else
            FleetLoadingSkeleton(
                width: 132,
                height: min(valueSize, 90) * 1.2,
                label: "Loading fleet hashrate",
                tint: FleetTheme.panelSecondary
            )
            .accessibilityIdentifier("dashboard.hashrate.loading")
            #endif
        } else if hashrate.hasReading {
            let value = FleetFormat.hashrate(hashrate.value)
            headlineText(value)
                .font(.system(size: rateFontSize,
                              weight: adaptiveSurface || numberFirst ? .bold : .semibold,
                              design: rateFontDesign))
        } else {
            #if HASHFLEET_DESKTOP_ADAPTER
            heroText("Not reported", id: "dashboard.fleetHashrate", spoken: accessibleRate)
                .fleetFont(.title3, weight: .semibold)
            #else
            Text("Not reported").fleetFont(.title3, weight: .semibold)
            #endif
        }
    }

    private func headlineText(_ text: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopReadingText(text: text, oneLine: true, identifier: "dashboard.fleetHashrate",
                           spokenText: accessibleRate, exposeAsElement: true, rollingValue: hashrate.value)
        #else
        Text(text).monospacedDigit().fleetHeadlineNumericUpdate(text, reduceMotion: reduceMotion)
        #endif
    }

    private var rateFontSize: Double {
        #if HASHFLEET_DESKTOP_ADAPTER
        // Windows scales the TextBlock. Apply the cap to its effective size, not twice to the font.
        let scale = max(1, textScale)
        #else
        let scale = 1.0
        #endif
        if adaptiveSurface { return min(numberFirstSize * 1.15, 76 / scale) }
        return numberFirst ? min(numberFirstSize, 48 / scale) : min(valueSize, (compact ? 80 : 90) / scale)
    }

    private var rateFontDesign: Font.Design {
        #if HASHFLEET_DESKTOP_ADAPTER
        .default
        #else
        adaptiveSurface || numberFirst ? .default : .rounded
        #endif
    }

    @ViewBuilder
    private var rateUnit: some View {
        if !isInitialLoading, hashrate.hasReading {
            Text(FleetFormat.hashrateUnit(hashrate.value))
                .heroUnitAccessibility()
                .fleetFont(numberFirst ? .callout : .title3, weight: .medium)
                .heroForeground(secondaryInk)
        }
    }

    private func fleetStatus(keepsTextTogether: Bool = false) -> some View {
        let value = isDemo ? "\(deviceCount) sample miners"
            : (isInitialLoading ? "Connecting to miners…" : "\(onlineCount) of \(deviceCount) online")
        return statusLabel(value, symbol: isDemo ? "sparkles" : "circle.grid.2x2", id: "dashboard.fleetStatus",
                           keepsTextTogether: keepsTextTogether)
            .fleetFont(.footnote, weight: .semibold)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var powerStatus: some View {
        if !isInitialLoading, power.hasReading {
            let value = "\(FleetFormat.number(power.value)) W\(power.isPartial ? " subtotal" : "")"
            let text = numberFirst ? "Power: \(value)" : value
            let spoken = "\(power.isPartial ? "Reported power subtotal" : "Fleet power"), \(FleetFormat.number(power.value)) watts"
            statusLabel(text, symbol: "bolt", id: "dashboard.fleetPowerChip", spoken: spoken, animationValue: value)
                .fleetFont(numberFirst ? .caption : .footnote, weight: .semibold)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var refreshStatus: some View {
        let presentation = FleetHeroRefreshPresentation.resolve(.init(
            isDemo: isDemo, isInitialLoading: isInitialLoading, isRefreshing: isRefreshing,
            realtimeMonitoring: realtimeMonitoring, liveConnectionCount: liveConnectionCount,
            liveFallbackCount: liveFallbackCount
        ))
        return HStack(spacing: 6) {
            if presentation.showsProgress {
                #if HASHFLEET_DESKTOP_ADAPTER
                ProgressView().resizable().frame(width: 12.0, height: 12.0).heroDecorative()
                #else
                ProgressView().tint(FleetTheme.panelInk).controlSize(.mini)
                #endif
            }
            heroText(presentation.text, id: "dashboard.refreshMode")
                .fleetFont(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        }
        .heroForeground(FleetTheme.panelSecondary)
    }

    private func heroText(_ text: String, id: String, spoken: String? = nil) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopReadingText(text: text, identifier: id, spokenText: spoken, exposeAsElement: true)
        #else
        Text(text).accessibilityIdentifier(id)
        #endif
    }

    @ViewBuilder
    private func statusLabel(
        _ text: String, symbol: String, id: String, spoken: String? = nil, animationValue: String? = nil,
        keepsTextTogether: Bool = false
    ) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        HStack(spacing: 6) {
            DesktopHeroStatusIcon(symbol: symbol)
            heroText(text, id: id, spoken: spoken)
                .fixedSize(horizontal: keepsTextTogether, vertical: false)
        }
        #else
        let label = Label {
            Text(text).fleetNumericUpdate(animationValue ?? text, reduceMotion: reduceMotion)
        } icon: {
            Image(systemName: symbol).accessibilityHidden(true)
        }
        if let spoken { label.accessibilityLabel(spoken).accessibilityIdentifier(id) } else {
            label.accessibilityIdentifier(id)
        }
        #endif
    }
}

private extension View {
    func heroForeground(_ color: Color) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        foregroundColor(color)
        #else
        foregroundStyle(color)
        #endif
    }

    func heroDecorative() -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        desktopDecorativeArtwork()
        #else
        accessibilityHidden(true)
        #endif
    }
}

private extension Text {
    @MainActor
    func heroHeadingTrait() -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        desktopSidebarText(isHeading: true)
        #else
        accessibilityAddTraits(.isHeader)
        #endif
    }

    @MainActor
    func heroUnitAccessibility() -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        desktopDecorativeText()
        #else
        self
        #endif
    }
}
