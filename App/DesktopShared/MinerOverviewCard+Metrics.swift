import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

/// Secondary metric presentations for MinerOverviewCard: skeleton placeholders, best-share,
/// power and status summaries, and the small metric row builder.
extension MinerOverviewCard {
    var skeletonSecondaryRow: some View {
        HStack(alignment: metricsBaselineAlignment, spacing: 10) {
            if compact {
                loadingBlock(width: 60, height: 14, cornerRadius: 3, label: "Loading power")
            }
            loadingBlock(width: 80, height: 14, cornerRadius: 3, label: "Loading difficulty")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardMetricsIdentifier("dashboard.bestRow.\(device.id.uuidString)")
    }

    var skeletonMetricsRow: some View {
        FleetHorizontalFit {
            HStack(spacing: 18) { skeletonMetricItems }
        } fallback: {
            VStack(alignment: .leading, spacing: 12) { skeletonMetricItems }
        }
    }

    @ViewBuilder private var skeletonMetricItems: some View {
        loadingBlock(width: 68, height: 14, cornerRadius: 3, label: "Loading temperature")
        loadingBlock(width: 68, height: 14, cornerRadius: 3, label: "Loading power")
        loadingBlock(width: 58, height: 14, cornerRadius: 3, label: "Loading fan speed")
    }

    @ViewBuilder
    var bestSummary: some View {
        if bestShare != nil || bestSessionShare != nil {
            FleetHorizontalFit {
                HStack(alignment: metricsBaselineAlignment, spacing: 12) {
                    bestMetricLabels
                }
                .fixedSize(horizontal: true, vertical: false)
            } fallback: {
                VStack(alignment: .leading, spacing: 4) {
                    bestMetricLabels
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var bestMetricLabels: some View {
        if let bestShare { bestLabel("Best", value: bestShare) }
        if let bestSessionShare { bestLabel("Session best", value: bestSessionShare) }
    }

    func bestLabel(_ title: String, value: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopReadingText(text: "\(title) \(value)",
                                  spokenText: "\(title) reported share difficulty, \(value)",
                                  exposeAsElement: true,
                                  rollingValue: snapshot?.info?.raw[title == "Best" ? "bestDiff" : "bestSessionDiff"]?.doubleValue)
            .fleetFont(.footnote)
            .metricForeground(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
        #else
        return Text("\(title) \(value)")
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
            .monospacedDigit()
            .fixedSize(horizontal: false, vertical: true)
            .fleetNumericUpdate(value, reduceMotion: reduceMotion)
            .accessibilityLabel("\(title) reported share difficulty, \(value)")
        #endif
    }

    var bestShare: String? {
        guard let info = snapshot?.info else { return nil }
        return MiningDifficultyFormat.short(info.raw["bestDiff"])
    }

    var bestSessionShare: String? {
        guard let info = snapshot?.info else { return nil }
        return MiningDifficultyFormat.short(info.raw["bestSessionDiff"])
    }

    var powerSummary: some View {
        let reading = snapshot?.info.flatMap { FleetFormat.sensor($0, keys: "power") }
        let value = reading.map { FleetFormat.number($0, decimals: 1) }
        let text = "Power: \(value.map { $0 + " W" } ?? "Not reported")"
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopReadingText(text: text,
                                  spokenText: "Power, \(value.map { $0 + " watts" } ?? "not reported")",
                                  exposeAsElement: true, rollingValue: reading)
            .fleetFont(.subheadline, weight: .medium)
            .metricForeground(FleetTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
        #else
        return Text(text)
            .fleetFont(.subheadline, weight: .medium)
            .foregroundStyle(FleetTheme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .fleetNumericUpdate(value, reduceMotion: reduceMotion)
            .accessibilityLabel("Power, \(value.map { $0 + " watts" } ?? "not reported")")
        #endif
    }

    func hardwareReadings(_ info: MinerInfo, includeFan: Bool = true) -> some View {
        FleetHorizontalFit {
            HStack(alignment: .top, spacing: 24) {
                hardwareReadingItems(info, includeFan: includeFan)
            }
            .fixedSize(horizontal: true, vertical: false)
        } fallback: {
            VStack(alignment: .leading, spacing: 8) {
                hardwareReadingItems(info, includeFan: includeFan)
            }
        }
    }

    @ViewBuilder
    private func hardwareReadingItems(_ info: MinerInfo, includeFan: Bool) -> some View {
        hardwareReading("Temperature", reading: FleetFormat.sensor(info, keys: "temp"),
                        unit: " °C", spokenUnit: "degrees Celsius")
        hardwareReading("Power", reading: FleetFormat.sensor(info, keys: "power"),
                        unit: " W", spokenUnit: "watts", decimals: 1)
        if includeFan {
            hardwareReading("Fan speed", reading: FleetFormat.sensor(info, keys: "fanspeed", "fanSpeed"),
                            unit: "%", spokenUnit: "percent")
        }
    }

    var statusBadge: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopMinerStatusBadge(state: presentationState)
        #else
        FleetMinerStatusBadge(state: presentationState)
        #endif
    }

    private func hardwareReading(_ title: String, reading: Double?, unit: String, spokenUnit: String,
                                 decimals: Int = 0) -> some View {
        let value = reading.map { FleetFormat.number($0, decimals: decimals) }
        let valueText = value.map { $0 + unit } ?? "Not reported"
        let spoken = "\(title), \(value.map { $0 + " " + spokenUnit } ?? "not reported")"
        #if HASHFLEET_DESKTOP_ADAPTER
        return VStack(alignment: .leading, spacing: 3) {
            DesktopReadingText(text: title)
                .fleetFont(.footnote)
                .metricForeground(FleetTheme.secondary)
                .desktopMinerCardDecoration()
            DesktopReadingText(text: valueText, oneLine: true, spokenText: spoken,
                               exposeAsElement: true, rollingValue: reading)
                .fleetFont(.subheadline, weight: .semibold)
                .metricForeground(FleetTheme.ink)
        }
        .fixedSize(horizontal: false, vertical: true)
        #else
        return VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
            Text(valueText)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
                .monospacedDigit()
                .fleetNumericUpdate(value, reduceMotion: reduceMotion)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        #endif
    }

    /// The adapter's native skeleton keeps the original dimensions, radius and spoken label.
    func loadingBlock(width: CGFloat, height: CGFloat, cornerRadius: CGFloat, label: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopMinerCardLoading(width: Double(width), height: Double(height),
                                       cornerRadius: Double(cornerRadius), label: label,
                                       tint: FleetTheme.secondary.opacity(0.18))
        #else
        return FleetLoadingSkeleton(width: width, height: height, cornerRadius: cornerRadius, label: label)
        #endif
    }

    /// Equal-height placeholders and equal-font, single-line labels share their bottom baseline.
    private var metricsBaselineAlignment: VerticalAlignment {
        #if HASHFLEET_DESKTOP_ADAPTER
        .bottom
        #else
        .firstTextBaseline
        #endif
    }
}

private extension View {
    func metricForeground(_ color: Color) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return foregroundColor(color)
        #else
        return foregroundStyle(color)
        #endif
    }

    func cardMetricsIdentifier(_ id: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return desktopMinerCardIdentifier(id)
        #else
        return accessibilityIdentifier(id)
        #endif
    }
}
