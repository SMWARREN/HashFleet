import SwiftUI
import WidgetKit

struct FleetInlineWidget: View {
    let presentation: FleetGlancePresentation

    var body: some View {
        Label {
            title
        } icon: {
            Image(systemName: "gauge.with.dots.needle.50percent")
        }
    }

    private var title: Text {
        if !presentation.hasMiners {
            return Text("Connect a miner")
        }
        if presentation.glance.isDemo {
            return presentation.isStale
                ? Text("Demo stale")
                : Text("Demo \(presentation.rate) \(presentation.rateUnit)")
        }
        if presentation.isStale {
            return Text("Fleet stale · \(presentation.glance.updatedAt, style: .time)")
        }
        return Text("\(presentation.rate) \(presentation.rateUnit)")
    }
}

struct FleetCircularWidget: View {
    let presentation: FleetGlancePresentation
    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if presentation.hasMiners && !presentation.isStale {
                onlineRing
                VStack(spacing: 1) {
                    Text(presentation.glance.isDemo ? "DEMO" :
                        "\(presentation.glance.onlineCount)/\(presentation.glance.minerCount) online")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .fleetWidgetAccentable(role: .badge)
                    Text(presentation.rate)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .fleetWidgetAccentable(role: .primaryMetric)
                    Text(presentation.rateUnit)
                        .font(.caption2.monospaced().weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(10)
                .privacySensitive()
            } else {
                VStack(spacing: 4) {
                    if presentation.hasMiners {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 17, weight: .medium))
                        Text(presentation.glance.isDemo ? "Demo stale" : "Stale")
                            .fleetWidgetAccentable(role: .badge)
                    } else {
                        FleetWidgetBrandMark(size: 26, monochrome: true)
                        Text("Connect")
                    }
                }
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(6)
            }
        }
    }

    // The ring represents the proportion of miners online in this reading.
    private var onlineRing: some View {
        let progress = Double(presentation.glance.onlineCount) / Double(presentation.glance.minerCount)
        return ZStack {
            Circle().strokeBorder(.primary.opacity(0.22), lineWidth: 1.5)
            if progress > 0 && !redactionReasons.contains(.privacy) && !redactionReasons.contains(.placeholder) {
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(.primary, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .fleetWidgetAccentable(role: .primaryMetric)
            }
        }
        .padding(4)
        .accessibilityHidden(true)
        .privacySensitive()
    }
}

struct FleetRectangularWidget: View {
    let presentation: FleetGlancePresentation

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Image(systemName: "gauge.with.dots.needle.50percent")
                    .font(.caption.weight(.semibold))
                    .fleetWidgetAccentable(role: .brandLogo)
                Text(FleetWidgetBrandAssets.displayName)
                    .font(.caption.weight(.semibold))
                if presentation.hasMiners && (presentation.isStale || presentation.glance.isDemo) {
                    Spacer(minLength: 2)
                    Text(presentation.badge)
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .fleetWidgetAccentable(role: .badge)
                        .layoutPriority(1)
                }
            }
            if presentation.hasMiners {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(presentation.rate)
                        .font(.system(.title2, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .fleetWidgetAccentable(role: .primaryMetric)
                    Text(presentation.rateUnit)
                        .font(.caption.monospaced().weight(.medium))
                        .foregroundStyle(.secondary)
                }
                .privacySensitive()

                footer
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            } else {
                Text("Connect a miner")
                    .font(.headline)
                    .fleetWidgetAccentable(role: .primaryMetric)
                Label("Open app", systemImage: "arrow.up.right")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var footer: some View {
        if presentation.glance.isDemo {
            Text("Sample data")
        } else if presentation.isStale {
            Text("Saved \(presentation.glance.updatedAt, style: .time)")
        } else {
            let status = Text("\(presentation.glance.onlineCount) of \(presentation.glance.minerCount) online")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    status.fixedSize()
                    Text("· \(presentation.glance.updatedAt, style: .time)").fixedSize()
                }
                status
            }
        }
    }
}
