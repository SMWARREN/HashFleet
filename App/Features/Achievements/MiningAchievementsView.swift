#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

struct MiningAchievementsView: View {
    let devices: [MinerDevice]
    #if HASHFLEET_DESKTOP_ADAPTER
    var database: MinerTelemetryDatabase?
    @Environment(\.desktopTextScale) private var textScale
    private var usesExpandedLayout: Bool { textScale >= FleetTypography.expandedTextScale }
    #else
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fleetStandalonePage) private var standalonePage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    private var usesExpandedLayout: Bool { typeSize.isAccessibilitySize }
    #endif
    @State private var achievements: [AchievementEvent] = []
    @State private var hasLoaded = false
    @State private var selectedFilter: AchievementFilter = .all

    private struct HistoryRequest: Equatable {
        let devices: [UUID]
        let filter: AchievementFilter
    }

    enum AchievementFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case blocks = "Blocks Found"
        case shares = "Best Shares"

        var id: String { rawValue }

        var eventType: String? {
            switch self {
            case .all: nil
            case .blocks: "block_found"
            case .shares: "best_share"
            }
        }
    }

    var body: some View {
        ScrollView {
            #if HASHFLEET_DESKTOP_ADAPTER
            VStack(alignment: .leading, spacing: 16) { sections }
                .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
            #else
            LazyVStack(alignment: .leading, spacing: 16) {
                sections
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
            #endif
        }
        .fleetOverviewID("achievements.page")
        .background(FleetTheme.canvas)
        .fleetOverviewInk(FleetTheme.ink)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .navigationTitle("Mining Achievements")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !standalonePage {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .fleetToolbarButton()
                }
                .fleetUnadornedToolbarBackground()
            }
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Picker("Filter", selection: $selectedFilter) {
                        ForEach(AchievementFilter.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                } label: {
                    Label("Filter", systemImage: "line.3.horizontal.decrease.circle")
                }
                .fleetToolbarMenu()
                .accessibilityValue(selectedFilter.rawValue)
                .accessibilityIdentifier("achievements.filter")
            }
            .fleetUnadornedToolbarBackground()
        }
        #endif
        .task(id: HistoryRequest(devices: devices.map(\.id), filter: selectedFilter)) { await loadAchievements() }
    }

    @ViewBuilder private var sections: some View {
        introduction
        summary
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 8) {
            Text(selectedFilter == .all ? "Milestone history" : selectedFilter.rawValue)
                .fleetFont(.title3, weight: .semibold)
                .fleetOverviewID("achievements.historyHeading", heading: true)
            FleetSettingsPicker("Filter", valueTitle: selectedFilter.rawValue, selection: $selectedFilter,
                                choices: AchievementFilter.allCases.map { ($0, $0.rawValue) })
        }
        #else
        FleetSectionLabel(title: selectedFilter == .all ? "Milestone history" : selectedFilter.rawValue)
        #endif
        history
    }

    @ViewBuilder private var introduction: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: usesExpandedLayout, rowSpacing: 16, stackSpacing: 12) { introductionContent }
            .fleetCard(padding: 22, border: FleetWelcomeLighting.amber.opacity(0.30), cornerRadius: 24)
        #else
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = usesExpandedLayout
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 16))
        layout { introductionContent }
            .padding(FleetLayout.isMac ? 22 : 16)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        #endif
    }

    @ViewBuilder private var introductionContent: some View {
            VStack(alignment: .leading, spacing: 7) {
                Text("Every milestone counts")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                    .fleetOverviewID("achievements.introduction", heading: true)
                Text("Blocks found and best shares are tracked automatically.")
                    .fleetFont(.subheadline)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                #if DEBUG && !HASHFLEET_DESKTOP_ADAPTER
                if AchievementScreenshotHistory.isEnabled {
                    Label("Sample history", systemImage: "flask")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                }
                #endif
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            #if HASHFLEET_DESKTOP_ADAPTER
            FleetSidebarIconTile(style: .init(symbol: "trophy.fill", tint: .orange))
                .frame(width: 92, height: 72)
            #else
            Image(systemName: "trophy.fill")
                .font(.system(size: FleetLayout.isMac ? 43 : 31, weight: .medium))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: FleetLayout.isMac ? 92 : 60, height: FleetLayout.isMac ? 72 : 60)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
            #endif
    }

    @ViewBuilder private var summary: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        if usesExpandedLayout {
            VStack(alignment: .leading, spacing: 12) { counts }
        } else {
            FleetHorizontalFit {
                HStack(spacing: 12) { counts }
            } fallback: {
                VStack(alignment: .leading, spacing: 12) { counts }
            }
        }
        #else
        FleetMinerDetailGrid(maximumColumns: usesExpandedLayout ? 1 : 2,
                             minimumColumnWidth: 124, spacing: 12) {
            counts
        }
        #endif
    }

    @ViewBuilder private var counts: some View {
        countCard("Blocks found", filter: .blocks, symbol: "cube.fill", tint: FleetTheme.positive)
            .fleetOverviewID("achievements.blocksCount")
        countCard("Best shares", filter: .shares, symbol: "star.fill", tint: FleetTheme.accent)
            .fleetOverviewID("achievements.sharesCount")
    }

    private func countCard(_ title: String, filter: AchievementFilter, symbol: String, tint: Color) -> some View {
        let count = achievements.count { $0.eventType == filter.eventType }
        let loaded = hasLoaded || devices.isEmpty
        return VStack(alignment: .leading, spacing: 8) {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text(title)
                .fleetFont(.subheadline, weight: .semibold)
                .fleetOverviewInk(tint)
            #else
            Label(title, systemImage: symbol)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(tint)
            #endif
            Text(loaded ? count.formatted() : "—")
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetFont(.title, weight: .bold)
                #else
                .fleetFont(.title, weight: .bold, design: .rounded)
                .monospacedDigit()
                #endif
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .fleetCard(padding: 16, cornerRadius: 18)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityRepresentation { Text("\(title), \(loaded ? count.formatted() : "Loading")") }
        #endif
    }

    @ViewBuilder private var history: some View {
        if !hasLoaded && !devices.isEmpty {
            ProgressView("Loading achievements…")
                .frame(maxWidth: .infinity)
                .padding(24)
                .fleetCard()
        } else if filteredAchievements.isEmpty {
            emptyState
        } else {
            let groups = Dictionary(grouping: filteredAchievements) {
                Calendar.current.startOfDay(for: $0.timestamp)
            }
            ForEach(groups.keys.sorted(by: >), id: \.self) { date in
                VStack(alignment: .leading, spacing: 8) {
                    Text(date.formatted(date: .complete, time: .omitted))
                        .fleetFont(.subheadline, weight: .semibold)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fleetOverviewID("achievements.date.\(Int(date.timeIntervalSince1970))", heading: true)
                    ForEach(groups[date] ?? []) { achievement in
                        achievementRow(achievement)
                    }
                }
                #if !HASHFLEET_DESKTOP_ADAPTER
                .accessibilityElement(children: .contain)
                #endif
                .fleetOverviewID("achievements.section.\(Int(date.timeIntervalSince1970))")
            }
        }
    }

    private var filteredAchievements: [AchievementEvent] {
        Self.events(achievements, matching: selectedFilter)
    }

    static func events(_ events: [AchievementEvent], matching filter: AchievementFilter) -> [AchievementEvent] {
        guard let eventType = filter.eventType else { return events }
        return events.filter { $0.eventType == eventType }
    }

    private var emptyState: some View {
        let title = if achievements.isEmpty {
            "No achievements yet"
        } else if selectedFilter == .blocks {
            "No blocks found yet"
        } else {
            "No best shares yet"
        }
        return VStack(spacing: 14) {
            Text(title)
                .fleetFont(.title3, weight: .bold)
                .fleetOverviewID("achievements.emptyTitle", heading: true)
            Text(achievements.isEmpty
                ? "Your mining milestones will appear here."
                : "Change the filter to see your other milestones.")
                .fleetFont(.subheadline)
                .fleetOverviewInk(FleetTheme.secondary)
            if achievements.isEmpty {
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopBundledArtwork(resource: "BitsySleepy", width: 62, height: 62)
                Text("I’ll be ready to cheer for your first milestone!")
                    .fleetFont(.footnote)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fleetOverviewID("achievements.bitsy")
                #else
                BitsySays(
                    mood: .sleepy,
                    message: "I’ll be ready to cheer for your first milestone!",
                    size: 62,
                    forceReduceMotion: reduceMotion,
                    usesWelcomeBubble: true
                )
                .accessibilityIdentifier("achievements.bitsy")
                #endif
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .padding(.vertical, FleetLayout.isMac ? 22 : 10)
        .fleetCard(padding: 18, cornerRadius: 22)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        #endif
        .fleetOverviewID("achievements.emptySection")
    }

    func achievementRow(_ achievement: AchievementEvent) -> some View {
        AchievementMilestoneRow(event: achievement, minerName: minerName(for: achievement.minerId))
    }

    private func minerName(for minerId: String) -> String? {
        #if DEBUG && !HASHFLEET_DESKTOP_ADAPTER
        if AchievementScreenshotHistory.isEnabled {
            return AchievementScreenshotHistory.minerNames[minerId]
        }
        #endif
        return devices.first(where: { $0.id.uuidString == minerId })?.name
    }

    private func loadAchievements() async {
        #if DEBUG && !HASHFLEET_DESKTOP_ADAPTER
        if AchievementScreenshotHistory.isEnabled {
            achievements = AchievementScreenshotHistory.events
            hasLoaded = true
            return
        }
        #endif
        #if HASHFLEET_DESKTOP_ADAPTER
        let database = database
        #else
        let database: MinerTelemetryDatabase? = devices.isEmpty ? nil : .shared
        #endif
        let fetched = await Self.loadEvents(for: devices, database: database)
        guard !Task.isCancelled else { return }
        achievements = fetched
        hasLoaded = true
    }

    static func loadEvents(for devices: [MinerDevice], database: MinerTelemetryDatabase?) async -> [AchievementEvent] {
        guard let database, !devices.isEmpty else { return [] }
        let fetched = await withTaskGroup(of: [AchievementEvent].self) { group in
            for device in devices {
                group.addTask {
                    await database.getAchievements(minerId: device.id.uuidString)
                }
            }
            var results: [AchievementEvent] = []
            for await result in group { results.append(contentsOf: result) }
            return results
        }
        return fetched.sorted { ($0.timestamp, $0.id) > ($1.timestamp, $1.id) }
    }
}

private struct AchievementMilestoneRow: View {
    let event: AchievementEvent
    let minerName: String?
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var textScale
    private var usesExpandedLayout: Bool { textScale >= FleetTypography.expandedTextScale }
    #else
    @Environment(\.dynamicTypeSize) private var typeSize
    private var usesExpandedLayout: Bool { typeSize.isAccessibilitySize }
    #endif

    private var isBlock: Bool { event.eventType == MiningAchievementsView.AchievementFilter.blocks.eventType }

    var body: some View {
        row
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: 13, cornerRadius: 16)
            #if !HASHFLEET_DESKTOP_ADAPTER
            .accessibilityElement(children: .combine)
            #endif
            .fleetOverviewID("achievements.event.\(event.id)")
    }

    @ViewBuilder private var row: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: usesExpandedLayout, rowSpacing: 14, stackSpacing: 10) { rowContent }
        #else
        let layout = usesExpandedLayout ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        layout { rowContent }
        #endif
    }

    @ViewBuilder private var rowContent: some View {
        let tint = isBlock ? FleetTheme.positive : FleetTheme.accent
        HStack(spacing: 10) {
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetOverviewGlyph(kind: isBlock ? .check : .sparkles, tint: tint, size: 20)
                .frame(width: 40, height: 40)
                .fleetCard(padding: 0, fill: tint.opacity(0.10), cornerRadius: 11)
            #else
                Image(systemName: isBlock ? "cube.fill" : "star.fill")
                    .fleetFont(.headline)
                    .foregroundStyle(tint)
                    .frame(width: 40, height: 40)
                    .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
            #endif
            VStack(alignment: .leading, spacing: 3) {
                Text(isBlock ? "Block found" : "Best share")
                    .fleetFont(.headline, weight: .semibold)
                if let minerName {
                    Text(minerName).fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        VStack(alignment: usesExpandedLayout ? .leading : .trailing, spacing: 3) {
            if let height = event.blockHeight, isBlock {
                reading("Block height", value: FleetFormat.blockHeight(height))
            } else if let difficulty = event.difficulty, !isBlock {
                reading("Difficulty", value: MiningDifficultyFormat.short(difficulty) ?? "Not reported")
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            Text(event.timestamp.formatted(date: .omitted, time: .shortened))
                .fleetFont(.caption2, design: .monospaced)
                .fleetOverviewInk(FleetTheme.secondary)
            #else
            Text(event.timestamp, style: .time)
                .fleetFont(.caption2, design: .monospaced)
                .fleetOverviewInk(FleetTheme.secondary)
            #endif
        }
    }

    private func reading(_ title: String, value: String) -> some View {
        VStack(alignment: usesExpandedLayout ? .leading : .trailing, spacing: 2) {
            Text(title)
                .fleetFont(.caption2)
                .fleetOverviewInk(FleetTheme.secondary)
            Text(value)
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetFont(.subheadline, weight: .semibold)
                #else
                .fleetFont(.subheadline, weight: .semibold, design: .rounded)
                .monospacedDigit()
                #endif
        }
    }
}

#if DEBUG && !HASHFLEET_DESKTOP_ADAPTER
private enum AchievementScreenshotHistory {
    static let isEnabled = ProcessInfo.processInfo.arguments.contains("--ui-testing")
        && ProcessInfo.processInfo.arguments.contains("--ui-test-achievement-history")

    static let minerNames = ["workshop": "Workshop Gamma", "office": "Office Gamma", "supra": "Little Supra"]

    static var events: [AchievementEvent] {
        let base = Calendar.current.startOfDay(for: .now)
        return [
            AchievementEvent(id: 1, minerId: "workshop", eventType: "block_found",
                             timestamp: base.addingTimeInterval(52_200), blockHeight: 890123, difficulty: nil, metadata: nil),
            AchievementEvent(id: 2, minerId: "office", eventType: "best_share",
                             timestamp: base.addingTimeInterval(42_000), blockHeight: nil, difficulty: "18.40G", metadata: nil),
            AchievementEvent(id: 3, minerId: "supra", eventType: "best_share",
                             timestamp: base.addingTimeInterval(-31_200), blockHeight: nil, difficulty: "920.00M", metadata: nil)
        ]
    }
}
#endif

#if !HASHFLEET_DESKTOP_ADAPTER
#Preview {
    NavigationStack {
        MiningAchievementsView(devices: [])
    }
}
#endif
