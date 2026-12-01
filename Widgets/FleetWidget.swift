import SwiftUI
import WidgetKit
import AppIntents
import HashFleetCore

struct FleetWidgetRefreshPresentation: Equatable, Sendable {
    let isEnabled: Bool
    let message: String?
    var isRefreshing = false

    func invalidated(_ isInvalidated: Bool) -> Self {
        guard isEnabled, isRefreshing || isInvalidated else { return self }
        return Self(isEnabled: true, message: "Refreshing…", isRefreshing: true)
    }
}

struct FleetWidgetEntry: TimelineEntry {
    let date: Date
    let glance: FleetGlance
    var refresh: FleetWidgetRefreshPresentation?
    var isGalleryPreview = false

    var presentation: FleetGlancePresentation {
        FleetGlancePresentation(glance: glance, isStale: !isGalleryPreview && glance.isStale(at: max(date, Date())),
            refreshMessage: refresh?.message)
    }
}

struct FleetWidgetProvider: TimelineProvider, Sendable {
    private let storage: FleetGlanceStorage
    private let refreshStorage: FleetWidgetRefreshStorage
    private let read: FleetWidgetRefreshRunner.Read
    private let now: @Sendable () -> Date
    static let automaticReloadInterval: TimeInterval = 5 * 60

    init(storage: FleetGlanceStorage = .shared, refreshStorage: FleetWidgetRefreshStorage = .init(directory: nil),
         read: @escaping FleetWidgetRefreshRunner.Read = { try await FleetScheduledCheckReader().read($0) },
         now: @escaping @Sendable () -> Date = { Date() }) {
        self.storage = storage
        self.refreshStorage = refreshStorage
        self.read = read
        self.now = now
    }

    func placeholder(in context: Context) -> FleetWidgetEntry {
        FleetWidgetEntry(date: Date(), glance: .empty)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (FleetWidgetEntry) -> Void) {
        let date = now()
        guard context.isPreview else {
            completion(snapshot(at: date))
            return
        }
        let sample = FleetGlance(updatedAt: date, onlineCount: 3, minerCount: 4,
            hashrateGHs: 4_860, powerWatts: 93, isDemo: true)
        completion(FleetWidgetEntry(date: date, glance: sample, isGalleryPreview: true))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<FleetWidgetEntry>) -> Void) {
        let isPreview = context.isPreview
        Task {
            completion(await automaticTimeline(isPreview: isPreview))
        }
    }

    /// WidgetKit owns when this runs. Preview/snapshot rendering never grants network access.
    func automaticTimeline(isPreview: Bool = false) async -> Timeline<FleetWidgetEntry> {
        let date = now()
        let saved = storage.load()
        if !isPreview, !saved.isDemo, let state = refreshStorage.load(),
           state.configuration.isEnabled(at: date), state.configuration.automaticRefreshGeneration != nil,
           saved.minerCount == 0 || saved.minerCount == state.configuration.targets.count,
           entry(at: date, saved: saved, refreshed: state).glance.isStale(at: date) {
            // Await the real, identity-checked read and atomic persistence before returning entries.
            // This does not invoke an AppIntent or pretend to wake the containing app.
            _ = await FleetWidgetRefreshRunner(storage: refreshStorage, read: read, now: now)
                .refresh(automatically: true)
        }
        return timeline(at: now())
    }

    func snapshot(at date: Date) -> FleetWidgetEntry {
        entry(at: date, saved: storage.load(), refreshed: refreshStorage.load())
    }

    func timeline(at now: Date) -> Timeline<FleetWidgetEntry> {
        let saved = storage.load()
        let refreshed = refreshStorage.load()
        let first = entry(at: now, saved: saved, refreshed: refreshed)
        let glance = first.glance
        var dates = [now]
        // Rendering alone never changes an observation time. getTimeline separately awaits a read.
        let staleAt = glance.updatedAt.addingTimeInterval(FleetGlance.freshnessInterval)
        if glance.minerCount > 0, staleAt > now, !glance.isStale(at: now) {
            dates.append(staleAt)
        }
        if let expires = refreshed?.configuration.expiresAt, expires > now, expires < now.addingTimeInterval(15 * 60) {
            dates.append(expires)
        }
        // A provider execution during an intent must not archive an endless loading state.
        if let expires = refreshed?.lease?.expiresAt, expires > now {
            dates.append(expires)
        }
        let entries = Set(dates).sorted().map { entry(at: $0, saved: saved, refreshed: refreshed) }
        let automatic = !saved.isDemo && first.refresh?.isEnabled == true
            && refreshed?.configuration.automaticRefreshGeneration != nil
        let interval = automatic ? Self.automaticReloadInterval : 15 * 60
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(interval)))
    }

    private func entry(at date: Date, saved: FleetGlance, refreshed: FleetWidgetRefreshState?) -> FleetWidgetEntry {
        // Never relabel Demo, mix inventories or advance an observation timestamp during rendering.
        guard !saved.isDemo, let refreshed else { return FleetWidgetEntry(date: date, glance: saved) }
        let sameInventorySize = saved.minerCount == 0 || saved.minerCount == refreshed.configuration.targets.count
        let enabled = sameInventorySize && refreshed.configuration.isEnabled(at: date)
        var glance = saved
        // Permission expiry disables new reads, not the last valid observation already saved.
        if sameInventorySize, let candidate = refreshed.glance, candidate.isValid, !candidate.isDemo,
           candidate.minerCount == refreshed.configuration.targets.count,
           saved.minerCount == 0 || saved.minerCount == candidate.minerCount,
           candidate.updatedAt <= date.addingTimeInterval(5),
           saved.minerCount == 0 || candidate.updatedAt > saved.updatedAt {
            glance = candidate
        }
        let waitingForAutomatic = enabled && refreshed.configuration.automaticRefreshGeneration != nil
            && glance.isStale(at: date)
        let refreshing = enabled && refreshed.lease.map { $0.startedAt <= date && date < $0.expiresAt } == true
        let expiredLease = enabled && refreshed.lease.map { date >= $0.expiresAt } == true
        let message = enabled
            ? (refreshing ? "Refreshing…" : expiredLease ? FleetWidgetRefreshOutcome.timedOut.widgetMessage
                : refreshed.lastOutcome?.widgetMessage ?? (waitingForAutomatic ? "Auto refresh · waiting for iOS" : nil))
            : FleetWidgetRefreshOutcome.needsSetup.widgetMessage
        return FleetWidgetEntry(date: date, glance: glance,
            refresh: .init(isEnabled: enabled, message: message, isRefreshing: refreshing))
    }
}

struct FleetWidget: Widget {
    let kind = "HashFleet.Fleet"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FleetWidgetProvider(refreshStorage: .shared)) { entry in
            FleetWidgetView(entry: entry)
                .widgetURL(FleetWidgetTheme.deepLink)
                .containerBackground(for: .widget) { FleetWidgetBackground() }
        }
        .configurationDisplayName("Fleet at a glance")
        .description(
            "Saved fleet readings with optional read-only local refresh."
            + " Readings older than a minute are marked stale."
        )
        .supportedFamilies([
            .systemSmall,
            .systemMedium,
            .systemLarge,
            .accessoryInline,
            .accessoryCircular,
            .accessoryRectangular
        ])
        .contentMarginsDisabled()
    }
}

struct FleetWidgetView: View {
    let entry: FleetWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        FleetWidgetContent(entry: entry, family: family)
            // WidgetKit supplies .invalidated immediately after a tap until the new timeline arrives.
            // Local @State and an on-tap Task cannot drive an archived widget's loading UI.
            .invalidatableContent()
    }
}

/// Explicit family input lets the same production content be rendered without faking a get-only environment value.
struct FleetWidgetContent: View {
    let entry: FleetWidgetEntry
    let family: WidgetFamily
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        let refresh = entry.refresh?.invalidated(redactionReasons.contains(.invalidated))
        Group {
            switch family {
            case .accessoryInline:
                FleetInlineWidget(presentation: entry.presentation)
            case .accessoryCircular:
                FleetCircularWidget(presentation: entry.presentation)
            case .accessoryRectangular:
                FleetRectangularWidget(presentation: entry.presentation)
            case .systemMedium:
                FleetMediumWidget(presentation: entry.presentation, renderingMode: renderingMode, refresh: refresh)
            case .systemLarge:
                FleetLargeWidget(presentation: entry.presentation, renderingMode: renderingMode, refresh: refresh)
            default:
                FleetSmallWidget(presentation: entry.presentation, renderingMode: renderingMode, refresh: refresh)
            }
        }
        .modifier(FleetWidgetPrivacy(presentation: entry.presentation))
        // Keep this sibling outside the privacy summary's children:.ignore, so VoiceOver can
        // reach the action without exposing redacted aggregate text. The header reserves its slot.
        .overlay(alignment: .topTrailing) {
            if [.systemSmall, .systemMedium, .systemLarge].contains(family), let refresh {
                FleetWidgetRefreshButton(presentation: refresh)
                    .padding(.trailing, family == .systemLarge ? 11 : 8)
                    .padding(.top, family == .systemLarge ? 8 : 4)
            }
        }
    }
}

private struct FleetWidgetBackground: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        if renderingMode == .fullColor && [.systemSmall, .systemMedium, .systemLarge].contains(family) {
            FleetHomeWidgetBackground()
        } else {
            FleetWidgetTheme.canvas
        }
    }
}

struct FleetHomeWidgetBackground: View {
    var body: some View {
        ZStack {
            FleetWidgetTheme.homeCanvas
            RadialGradient(colors: [FleetWidgetTheme.homeGlow, .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 185)
        }
        .overlay {
            GeometryReader { geometry in
                let width = geometry.size.width
                let height = geometry.size.height
                Path { path in
                    path.move(to: CGPoint(x: width * 0.45, y: 0))
                    path.addQuadCurve(to: CGPoint(x: width, y: min(height * 0.45, 89)),
                                      control: CGPoint(x: width * 0.88, y: 14))
                }
                .stroke(FleetWidgetTheme.homeAccent.opacity(0.23), lineWidth: 1)
            }
        }
        .accessibilityHidden(true)
    }
}

struct FleetSmallWidget: View {
    let presentation: FleetGlancePresentation
    let renderingMode: WidgetRenderingMode
    var refresh: FleetWidgetRefreshPresentation?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FleetHomeWidgetHeader(hasMiners: presentation.hasMiners, hasRefresh: refresh != nil)
            Spacer(minLength: 4)
            if presentation.hasMiners {
                VStack(alignment: .leading, spacing: 3) {
                    FleetHomeWidgetBadge(title: presentation.badge)
                    FleetHomeWidgetRate(presentation: presentation, size: 34)
                }
                Spacer(minLength: 4)
                FleetHomeWidgetFooter(presentation: presentation, refresh: refresh, stacked: true)
            } else {
                HStack(spacing: 4) {
                    Text("Connect a miner")
                        .font(.headline.weight(.bold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    FleetHomeWidgetArtwork(size: 45)
                }
                Spacer(minLength: 0)
                FleetHomeWidgetOpenLabel()
            }
        }
        .fleetHomeWidgetSurface(renderingMode: renderingMode, inset: 15)
    }
}

struct FleetMediumWidget: View {
    let presentation: FleetGlancePresentation
    let renderingMode: WidgetRenderingMode
    var refresh: FleetWidgetRefreshPresentation?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FleetHomeWidgetHeader(hasMiners: presentation.hasMiners, hasRefresh: refresh != nil,
                                  badge: presentation.hasMiners ? presentation.badge : nil)
            if presentation.hasMiners {
                Spacer(minLength: 0)
                HStack(spacing: 13) {
                    FleetHomeWidgetRate(presentation: presentation, size: 38)
                    VStack(alignment: .leading, spacing: 4) {
                        FleetHomeWidgetMetric(title: "POWER", symbol: "bolt", value: presentation.power, unit: "W")
                        Text("\(presentation.glance.onlineCount) of \(presentation.glance.minerCount) online")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(FleetWidgetTheme.homeMuted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .privacySensitive()
                    }
                    .frame(width: 112)
                }
                Spacer(minLength: 0)
                FleetHomeWidgetFooter(presentation: presentation, refresh: refresh, showsOnlineCount: false)
            } else {
                Spacer(minLength: 0)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Your fleet starts here.")
                            .font(.title3.weight(.bold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                        Text("Connect a miner to see your fleet’s readings here.")
                            .font(.caption)
                            .foregroundStyle(FleetWidgetTheme.homeMuted)
                            .lineLimit(2)
                        FleetHomeWidgetOpenLabel()
                    }
                    Spacer(minLength: 0)
                    FleetHomeWidgetArtwork(size: 83)
                }
                Spacer(minLength: 0)
            }
        }
        .fleetHomeWidgetSurface(renderingMode: renderingMode, inset: 16)
    }
}

struct FleetLargeWidget: View {
    let presentation: FleetGlancePresentation
    let renderingMode: WidgetRenderingMode
    var refresh: FleetWidgetRefreshPresentation?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            FleetHomeWidgetHeader(hasMiners: presentation.hasMiners, hasRefresh: refresh != nil,
                                  badge: presentation.hasMiners ? presentation.badge : nil)
            Spacer(minLength: 0)
            if presentation.hasMiners {
                FleetHomeWidgetRate(presentation: presentation, size: 54, unitSpacing: 10)
                    .padding(.bottom, 2)
                HStack(spacing: 9) {
                    FleetHomeWidgetMetric(title: "FLEET POWER", symbol: "bolt",
                                          value: presentation.power, unit: "W")
                    if let efficiency = presentation.efficiencyJPerTH {
                        FleetHomeWidgetMetric(title: "EFFICIENCY", symbol: "leaf", value: efficiency, unit: "J/TH")
                    }
                }
                FleetHomeWidgetMetric(title: "ONLINE STATUS", symbol: "server.rack",
                    value: "\(presentation.glance.onlineCount) of \(presentation.glance.minerCount)",
                    unit: presentation.glance.isDemo ? "sample miners" : "miners online", unitFont: .caption)
                Spacer(minLength: 0)
                FleetHomeWidgetFooter(presentation: presentation, refresh: refresh, fullDate: true, showsOnlineCount: false)
            } else {
                VStack(spacing: 10) {
                    FleetHomeWidgetArtwork(size: 112)
                        .padding(.bottom, 2)
                    Text("Your fleet starts here.")
                        .font(.title2.weight(.bold))
                    Text("Connect a miner in Hash Fleet to see hashrate, power, and online status here.")
                        .font(.subheadline)
                        .foregroundStyle(FleetWidgetTheme.homeMuted)
                        .padding(.horizontal, 14)
                    FleetHomeWidgetOpenLabel()
                        .padding(.top, 4)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
        }
        .fleetHomeWidgetSurface(renderingMode: renderingMode, inset: 20)
    }
}

private extension View {
    func fleetHomeWidgetSurface(renderingMode: WidgetRenderingMode, inset: CGFloat) -> some View {
        foregroundStyle(renderingMode == .fullColor ? FleetWidgetTheme.ink : Color.primary)
            .padding(inset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct FleetHomeWidgetHeader: View {
    let hasMiners: Bool
    let hasRefresh: Bool
    var badge: String?

    var body: some View {
        HStack(spacing: 5) {
            if hasMiners {
                FleetWidgetBrandMark()
                    .foregroundStyle(FleetWidgetTheme.homeAccent)
                    .fleetWidgetAccentable(role: .brandLogo)
            }
            Text(FleetWidgetBrandAssets.displayName)
                .font(.subheadline.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            if let badge { FleetHomeWidgetBadge(title: badge) }
            if hasRefresh { Color.clear.frame(width: 38, height: 22).accessibilityHidden(true) }
        }
        .frame(minHeight: 22)
    }
}

private struct FleetHomeWidgetBadge: View {
    let title: String
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        HStack(spacing: 4) {
            Circle().frame(width: 4, height: 4)
            Text(title)
                .font(.caption2.monospaced().weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(renderingMode == .fullColor ? FleetWidgetTheme.homeAccent : Color.primary)
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(renderingMode == .fullColor ? FleetWidgetTheme.homeBadgeFill : .clear, in: Capsule())
        .fleetWidgetAccentable(role: .badge)
        .fixedSize(horizontal: true, vertical: false)
    }
}

private struct FleetHomeWidgetRate: View {
    let presentation: FleetGlancePresentation
    let size: CGFloat
    var unitSpacing: CGFloat = 4
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(presentation.rateLabel)
                .font(.caption2.monospaced().weight(.semibold))
                .foregroundStyle(FleetWidgetTheme.homeMuted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: unitSpacing) {
                Text(presentation.rate)
                    .font(.system(size: size * scale, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .fleetWidgetAccentable(role: .primaryMetric)
                Text(presentation.rateUnit)
                    .font(.subheadline.monospaced().weight(.medium))
                    .foregroundStyle(FleetWidgetTheme.homeMuted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.55)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .privacySensitive()
    }
}

private struct FleetHomeWidgetMetric: View {
    let title: String
    let symbol: String
    let value: String
    let unit: String
    var unitFont: Font = .subheadline
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .foregroundStyle(renderingMode == .fullColor ? FleetWidgetTheme.homeAccent : Color.primary)
                Text(title)
                    .foregroundStyle(FleetWidgetTheme.homeMuted)
            }
            .font(.caption2.monospaced().weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                Text(unit)
                    .font(unitFont.weight(.medium))
                    .foregroundStyle(FleetWidgetTheme.homeMuted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.65)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(renderingMode == .fullColor ? FleetWidgetTheme.homePanel : .clear,
                    in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(renderingMode == .fullColor ? FleetWidgetTheme.homeRule : .primary.opacity(0.22))
        }
        .privacySensitive()
    }
}

private struct FleetHomeWidgetFooter: View {
    let presentation: FleetGlancePresentation
    let refresh: FleetWidgetRefreshPresentation?
    var stacked = false
    var fullDate = false
    var showsOnlineCount = true
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Rectangle()
                .fill(renderingMode == .fullColor ? FleetWidgetTheme.homeRule : .primary.opacity(0.22))
                .frame(height: 1)
                .accessibilityHidden(true)
            if stacked {
                VStack(alignment: .leading, spacing: 3) {
                    status
                    timestamp
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    if showsOnlineCount || refresh?.message != nil || presentation.isStale || presentation.glance.isDemo {
                        status
                        Spacer(minLength: 0)
                    }
                    timestamp.fixedSize()
                }
            }
        }
        .font(.caption2.weight(.medium))
        .foregroundStyle(FleetWidgetTheme.homeMuted)
    }

    private var status: some View {
        Text(refresh?.message ?? presentation.status)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
    }

    @ViewBuilder
    private var timestamp: some View {
        if !presentation.glance.isDemo {
            FleetWidgetTimestamp(date: presentation.glance.updatedAt, compact: !fullDate)
        }
    }
}

private struct FleetHomeWidgetArtwork: View {
    let size: CGFloat

    var body: some View {
        FleetWidgetBrandMark(size: size)
            .foregroundStyle(FleetWidgetTheme.homeAccent)
            .fleetWidgetAccentable(role: .brandLogo)
    }
}

private struct FleetHomeWidgetOpenLabel: View {
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        Label("Open app to connect", systemImage: "arrow.up.right")
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(renderingMode == .fullColor ? FleetWidgetTheme.homeAccent : Color.primary)
            .fleetWidgetAccentable(role: .badge)
    }
}

struct FleetWidgetRefreshButton: View {
    let presentation: FleetWidgetRefreshPresentation

    var body: some View {
        Group {
            if presentation.isEnabled {
                Button(intent: RefreshFleetWidgetIntent()) {
                    Group {
                        if presentation.isRefreshing {
                            // Indeterminate circular ProgressView becomes an empty capacity gauge
                            // in widgets. Archive an explicit activity ring instead of a blank spinner.
                            Circle()
                                .trim(from: 0.12, to: 0.85)
                                .stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                .frame(width: 16, height: 16)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(presentation.isRefreshing)
                .accessibilityLabel(presentation.isRefreshing ? "Refreshing fleet" : "Refresh fleet")
                .accessibilityHint(presentation.isRefreshing
                    ? "Reading local miners. The saved reading stays visible until this finishes."
                    : presentation.message ?? "Requires unlock and the miners' local network. Read only.")
                .accessibilityIdentifier("widget.refresh")
            } else {
                Link(destination: FleetWidgetTheme.deepLink) {
                    Image(systemName: "arrow.up.right")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Open Hash Fleet to prepare refresh")
                .accessibilityIdentifier("widget.prepareRefresh")
            }
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(FleetWidgetTheme.orange)
        .fleetWidgetAccentable(role: .badge)
    }
}
