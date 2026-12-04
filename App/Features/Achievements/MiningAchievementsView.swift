import SwiftUI
import HashFleetCore

struct MiningAchievementsView: View {
    let devices: [MinerDevice]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.fleetStandalonePage) private var standalonePage
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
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
            LazyVStack(alignment: .leading, spacing: 16) {
                introduction
                summary
                FleetSectionLabel(title: selectedFilter == .all ? "Milestone history" : selectedFilter.rawValue)
                history
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.listContentWidth)
        }
        .accessibilityIdentifier("achievements.page")
        .background(FleetTheme.canvas)
        .foregroundStyle(FleetTheme.ink)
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
        .task(id: HistoryRequest(devices: devices.map(\.id), filter: selectedFilter)) { await loadAchievements() }
    }

    private var introduction: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            VStack(alignment: .leading, spacing: 7) {
                Text("Every milestone counts")
                    .fleetFont(FleetLayout.isMac ? .largeTitle : .title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                Text("Blocks found and best shares are tracked automatically.")
                    .fleetFont(.subheadline)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                #if DEBUG
                if AchievementScreenshotHistory.isEnabled {
                    Label("Sample history", systemImage: "flask")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                }
                #endif
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "trophy.fill")
                .font(.system(size: FleetLayout.isMac ? 43 : 31, weight: .medium))
                .foregroundStyle(FleetTheme.accent)
                .frame(width: FleetLayout.isMac ? 92 : 60, height: FleetLayout.isMac ? 72 : 60)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))
                .accessibilityHidden(true)
        }
        .padding(FleetLayout.isMac ? 22 : 16)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var summary: some View {
        FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 2,
                             minimumColumnWidth: 124, spacing: 12) {
            countCard("Blocks found", filter: .blocks, symbol: "cube.fill", tint: FleetTheme.positive)
                .accessibilityIdentifier("achievements.blocksCount")
            countCard("Best shares", filter: .shares, symbol: "star.fill", tint: FleetTheme.accent)
                .accessibilityIdentifier("achievements.sharesCount")
        }
    }

    private func countCard(_ title: String, filter: AchievementFilter, symbol: String, tint: Color) -> some View {
        let count = achievements.count { $0.eventType == filter.eventType }
        let loaded = hasLoaded || devices.isEmpty
        return VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(tint)
            Text(loaded ? count.formatted() : "—")
                .fleetFont(.title, weight: .bold, design: .rounded)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .fleetCard(padding: 16, cornerRadius: 18)
        .accessibilityRepresentation { Text("\(title), \(loaded ? count.formatted() : "Loading")") }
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
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(groups[date] ?? []) { achievement in
                        achievementRow(achievement)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("achievements.section.\(Int(date.timeIntervalSince1970))")
            }
        }
    }

    private var filteredAchievements: [AchievementEvent] {
        guard let eventType = selectedFilter.eventType else { return achievements }
        return achievements.filter { $0.eventType == eventType }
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
                .accessibilityAddTraits(.isHeader)
            Text(achievements.isEmpty
                ? "Your mining milestones will appear here."
                : "Change the filter to see your other milestones.")
                .fleetFont(.subheadline)
                .foregroundStyle(FleetTheme.secondary)
            if achievements.isEmpty {
                BitsySays(
                    mood: .sleepy,
                    message: "I’ll be ready to cheer for your first milestone!",
                    size: 62,
                    forceReduceMotion: reduceMotion,
                    usesWelcomeBubble: true
                )
                .accessibilityIdentifier("achievements.bitsy")
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .padding(.vertical, FleetLayout.isMac ? 22 : 10)
        .fleetCard(padding: 18, cornerRadius: 22)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("achievements.emptySection")
    }

    func achievementRow(_ achievement: AchievementEvent) -> some View {
        AchievementMilestoneRow(event: achievement, minerName: minerName(for: achievement.minerId))
    }

    private func minerName(for minerId: String) -> String? {
        #if DEBUG
        if AchievementScreenshotHistory.isEnabled {
            return AchievementScreenshotHistory.minerNames[minerId]
        }
        #endif
        return devices.first(where: { $0.id.uuidString == minerId })?.name
    }

    private func loadAchievements() async {
        #if DEBUG
        if AchievementScreenshotHistory.isEnabled {
            achievements = AchievementScreenshotHistory.events
            hasLoaded = true
            return
        }
        #endif
        let fetched = await withTaskGroup(of: [AchievementEvent].self) { group in
            for device in devices {
                group.addTask {
                    await MinerTelemetryDatabase.shared.getAchievements(minerId: device.id.uuidString)
                }
            }
            var results: [AchievementEvent] = []
            for await result in group { results.append(contentsOf: result) }
            return results
        }
        guard !Task.isCancelled else { return }
        achievements = fetched.sorted { ($0.timestamp, $0.id) > ($1.timestamp, $1.id) }
        hasLoaded = true
    }
}

private struct AchievementMilestoneRow: View {
    let event: AchievementEvent
    let minerName: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isBlock: Bool { event.eventType == MiningAchievementsView.AchievementFilter.blocks.eventType }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        let tint = isBlock ? FleetTheme.positive : FleetTheme.accent
        layout {
            HStack(spacing: 10) {
                Image(systemName: isBlock ? "cube.fill" : "star.fill")
                    .fleetFont(.headline)
                    .foregroundStyle(tint)
                    .frame(width: 40, height: 40)
                    .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(isBlock ? "Block found" : "Best share")
                        .fleetFont(.headline, weight: .semibold)
                    if let minerName {
                        Text(minerName)
                            .fleetFont(.caption)
                            .foregroundStyle(FleetTheme.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 3) {
                if let height = event.blockHeight, isBlock {
                    reading("Block height", value: FleetFormat.blockHeight(height))
                } else if let difficulty = event.difficulty, !isBlock {
                    reading("Difficulty", value: FleetFormat.difficulty(difficulty))
                }
                Text(event.timestamp, style: .time)
                    .fleetFont(.caption2, design: .monospaced)
                    .foregroundStyle(FleetTheme.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 13, cornerRadius: 16)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("achievements.event.\(event.id)")
    }

    private func reading(_ title: String, value: String) -> some View {
        VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
            Text(title)
                .fleetFont(.caption2)
                .foregroundStyle(FleetTheme.secondary)
            Text(value)
                .fleetFont(.subheadline, weight: .semibold, design: .rounded)
                .monospacedDigit()
        }
    }
}

#if DEBUG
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

#Preview {
    NavigationStack {
        MiningAchievementsView(devices: [])
    }
}
