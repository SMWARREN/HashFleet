import ActivityKit
import SwiftUI
import WidgetKit

struct FleetLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        let activityConfig = ActivityConfiguration(for: FleetActivityAttributes.self) { context in
            FleetLockScreenActivity(presentation: presentation(for: context))
                .widgetURL(FleetWidgetTheme.deepLink)
        } dynamicIsland: { context in
            let snapshot = presentation(for: context)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    FleetActivityBrand()
                        .foregroundStyle(FleetWidgetTheme.panelInk)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if snapshot.hasMiners {
                        FleetActivityBadge(title: snapshot.badge, palette: .island)
                            .privacySensitive()
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    FleetExpandedActivity(presentation: snapshot)
                }
            } compactLeading: {
                FleetCompactActivityLeading(presentation: snapshot)
            } compactTrailing: {
                FleetCompactActivityTrailing(presentation: snapshot)
            } minimal: {
                FleetMinimalActivity(presentation: snapshot)
            }
            .widgetURL(FleetWidgetTheme.deepLink)
            .keylineTint(FleetWidgetTheme.islandAccent)
        }

        if #available(iOS 18.0, *) {
            return activityConfig.supplementalActivityFamilies([.small])
        } else {
            return activityConfig
        }
    }

    private func presentation(for context: ActivityViewContext<FleetActivityAttributes>) -> FleetGlancePresentation {
        FleetGlancePresentation(
            glance: context.state.glance,
            isStale: context.isStale || context.state.glance.isStale(at: Date())
        )
    }
}

private struct FleetLockScreenActivity: View {
    let presentation: FleetGlancePresentation

    var body: some View {
        if #available(iOS 18.0, *) {
            FleetAdaptiveLockScreenActivity(presentation: presentation)
        } else {
            FleetStandardLockScreenActivity(presentation: presentation)
        }
    }
}

@available(iOS 18.0, *)
private struct FleetAdaptiveLockScreenActivity: View {
    let presentation: FleetGlancePresentation
    @Environment(\.activityFamily) private var activityFamily

    var body: some View {
        if activityFamily == .small {
            FleetSmallSupplementalActivity(presentation: presentation)
                .activityBackgroundTint(FleetWidgetTheme.charcoal)
                .activitySystemActionForegroundColor(FleetWidgetTheme.panelAccent)
        } else {
            FleetStandardLockScreenActivity(presentation: presentation)
        }
    }
}

/// Small supplemental presentation for supported devices (e.g. Apple Watch Smart Stack mirroring).
struct FleetSmallSupplementalActivity: View {
    let presentation: FleetGlancePresentation

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                FleetWidgetBrand(isActivity: true)
                Spacer(minLength: 0)
                Text(presentation.badge)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(FleetWidgetTheme.panelAccent)
                    .lineLimit(1)
            }
            if presentation.hasMiners {
                Text("\(presentation.rate) \(presentation.rateUnit)")
                    .font(.system(.title3, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .privacySensitive()
                Text(presentation.status)
                    .font(.caption2)
                    .lineLimit(1)
                    .foregroundStyle(FleetWidgetTheme.panelSecondary)
            } else {
                Text("Open app to connect")
                    .font(.caption)
                    .foregroundStyle(FleetWidgetTheme.panelAccent)
            }
        }
        .padding(10)
        .foregroundStyle(FleetWidgetTheme.panelInk)
        .modifier(FleetWidgetPrivacy(presentation: presentation))
    }
}

struct FleetStandardLockScreenActivity: View {
    let presentation: FleetGlancePresentation
    private let palette = FleetActivityPalette.lockScreen

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                FleetActivityBrand()
                Spacer(minLength: 0)
                if presentation.hasMiners {
                    FleetActivityBadge(title: presentation.badge, palette: palette)
                }
            }
            if presentation.hasMiners {
                FleetActivityMetrics(presentation: presentation, palette: palette)
                FleetActivityFooter(presentation: presentation, palette: palette)
            } else {
                Text("Connect your first miner")
                    .font(.headline)
                Label("Open the app to connect a miner", systemImage: "arrow.up.right")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(palette.accent)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
        .foregroundStyle(palette.ink)
        .background { FleetHomeWidgetBackground() }
        .activityBackgroundTint(FleetWidgetTheme.homeCanvas)
        .activitySystemActionForegroundColor(palette.accent)
        .modifier(FleetWidgetPrivacy(presentation: presentation))
    }
}

struct FleetExpandedActivity: View {
    let presentation: FleetGlancePresentation
    private let palette = FleetActivityPalette.island

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if presentation.hasMiners {
                FleetActivityMetrics(presentation: presentation, palette: palette)
                FleetActivityFooter(presentation: presentation, palette: palette)
            } else {
                Label("Open Hash Fleet to connect your first miner", systemImage: "arrow.up.right")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(palette.accent)
            }
        }
        .padding(.top, 5)
        .foregroundStyle(palette.ink)
        .modifier(FleetWidgetPrivacy(presentation: presentation))
    }
}

struct FleetActivityBrand: View {
    var body: some View {
        HStack(spacing: 5) {
            FleetWidgetBrandMark(size: 22)
            Text(FleetWidgetBrandAssets.displayName)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .accessibilityLabel("Hash Fleet")
    }
}

struct FleetActivityBadge: View {
    let title: String
    let palette: FleetActivityPalette

    var body: some View {
        HStack(spacing: 4) {
            Circle().frame(width: 4, height: 4).accessibilityHidden(true)
            Text(title)
                .font(.caption2.monospaced().weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .foregroundStyle(palette.accent)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(palette.badge, in: Capsule())
    }
}

struct FleetActivityMetrics: View {
    let presentation: FleetGlancePresentation
    var palette: FleetActivityPalette = .island

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(presentation.rateLabel)
                    .font(.caption2.monospaced().weight(.semibold))
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(presentation.rate)
                        .font(.system(.largeTitle, design: .rounded).weight(.bold))
                        .monospacedDigit()
                    Text(presentation.rateUnit)
                        .font(.subheadline.monospaced().weight(.medium))
                        .foregroundStyle(palette.muted)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                Label("POWER", systemImage: "bolt")
                    .font(.caption2.monospaced().weight(.semibold))
                    .foregroundStyle(palette.accent)
                Text("\(presentation.power) W")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(minWidth: 86, alignment: .leading)
            .background(palette.tile, in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10).strokeBorder(palette.rule)
            }
        }
        .foregroundStyle(palette.ink)
        .privacySensitive()
    }
}

private struct FleetActivityFooter: View {
    let presentation: FleetGlancePresentation
    let palette: FleetActivityPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Rectangle()
                .fill(palette.rule)
                .frame(height: 1)
                .accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(presentation.status)
                    .font(.caption2.weight(.medium))
                    .lineLimit(2)
                Spacer(minLength: 0)
                FleetWidgetTimestamp(date: presentation.glance.updatedAt, compact: true)
                    .fixedSize()
            }
        }
        .foregroundStyle(palette.muted)
    }
}

private struct FleetCompactActivityLeading: View {
    let presentation: FleetGlancePresentation

    var body: some View {
        HStack(spacing: 3) {
            FleetWidgetBrandMark(size: 20)
            if presentation.glance.isDemo {
                Text("DEMO")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .lineLimit(1)
            }
        }
        .foregroundStyle(FleetWidgetTheme.islandAccent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presentation.glance.isDemo ? "Hash Fleet demo sample" : "Hash Fleet")
        .privacySensitive(presentation.hasMiners)
    }
}

private struct FleetCompactActivityTrailing: View {
    let presentation: FleetGlancePresentation

    var body: some View {
        Group {
            if !presentation.hasMiners {
                Text("OPEN")
                    .font(.caption2.monospaced().weight(.semibold))
            } else if presentation.isStale {
                Text("STALE")
                    .font(.caption2.monospaced().weight(.semibold))
                    .foregroundStyle(FleetWidgetTheme.islandAccent)
            } else {
                VStack(spacing: 0) {
                    Text(presentation.rate)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    Text(presentation.rateUnit)
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundStyle(FleetWidgetTheme.panelSecondary)
                }
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .foregroundStyle(FleetWidgetTheme.panelInk)
        .modifier(FleetWidgetPrivacy(presentation: presentation))
    }
}

struct FleetMinimalActivity: View {
    let presentation: FleetGlancePresentation

    var body: some View {
        Group {
            if presentation.glance.isDemo {
                Text("DEMO")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(FleetWidgetTheme.islandAccent)
            } else {
                FleetWidgetBrandMark(size: 22)
            }
        }
        .modifier(FleetWidgetPrivacy(presentation: presentation))
    }
}

struct FleetActivityPalette {
    let ink: Color
    let muted: Color
    let accent: Color
    let tile: Color
    let rule: Color
    let badge: Color

    static let lockScreen = Self(
        ink: FleetWidgetTheme.ink, muted: FleetWidgetTheme.homeMuted,
        accent: FleetWidgetTheme.homeAccent, tile: FleetWidgetTheme.homePanel,
        rule: FleetWidgetTheme.homeRule, badge: FleetWidgetTheme.homeBadgeFill
    )
    static let island = Self(
        ink: FleetWidgetTheme.panelInk, muted: FleetWidgetTheme.panelSecondary,
        accent: FleetWidgetTheme.islandAccent, tile: Color(red: 0.09, green: 0.10, blue: 0.12),
        rule: FleetWidgetTheme.islandAccent.opacity(0.23), badge: FleetWidgetTheme.islandAccent.opacity(0.16)
    )
}
