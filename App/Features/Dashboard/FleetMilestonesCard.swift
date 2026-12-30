import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

/// Summary of fleet block finds and achievements for the dashboard.
struct FleetMilestonesSummary: Equatable, Sendable {
    let totalBlocksFound: Int
    let latestBlockMinerName: String?
    let latestBlockHeight: Int?
    let latestBlockCoin: String?
    let latestBlockDate: Date?
    let bestShareDisplay: String?
    let bestShareMinerName: String?
    let totalMiners: Int

    init(
        devices: [MinerDevice],
        snapshots: [UUID: MinerSnapshot],
        blockObservations: [String: MinerBlockFoundObservation],
        latestEvent: MinerBlockFoundEvent?
    ) {
        self.totalMiners = devices.count

        // Block finds must come from verified evidence only. The raw firmware `blockFound`
        // counter resets to 0 on every reboot and re-climbs, so summing it (or the observation
        // mirror of it) reports phantom blocks after a power-cycle or reflash and stamps them
        // with the latest poll time (today). A guarded live `latestEvent` is the only in-memory
        // signal we trust here; historical counts come from the achievements database.
        var blocks = 0
        var latestMiner: String?
        var latestHeight: Int?
        var latestCoin: String?
        var latestDate: Date?

        if let event = latestEvent {
            blocks = 1
            latestMiner = event.minerName
            latestHeight = event.height
            latestCoin = event.coinLabel
            latestDate = event.occurredAt
        }

        _ = blockObservations

        self.totalBlocksFound = blocks
        self.latestBlockMinerName = latestMiner
        self.latestBlockHeight = latestHeight
        self.latestBlockCoin = latestCoin
        self.latestBlockDate = latestDate

        // Best share
        let shareSum = FleetBestShareSummary(devices: devices, snapshots: snapshots)
        self.bestShareDisplay = shareSum.bestEver?.displayString
        self.bestShareMinerName = shareSum.bestEver?.minerName
    }
}

/// Dedicated Dashboard Card for Blocks Found & Mining Achievements.
/// Gives prominent, permanent real-estate on the home screen to solo mining milestones.
struct FleetMilestonesCard: View {
    let devices: [MinerDevice]
    let snapshots: [UUID: MinerSnapshot]
    let blockObservations: [String: MinerBlockFoundObservation]
    let latestBlockEvent: MinerBlockFoundEvent?
    let isDemo: Bool
    let openAchievements: () -> Void
    #if HASHFLEET_DESKTOP_ADAPTER
    var database: MinerTelemetryDatabase?
    #endif

    @State private var dbBlockCount: Int = 0
    @State private var latestDbBlock: AchievementEvent?
    @State private var newBlockEventID: UUID?
    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #endif

    private var summary: FleetMilestonesSummary {
        FleetMilestonesSummary(
            devices: devices,
            snapshots: snapshots,
            blockObservations: blockObservations,
            latestEvent: latestBlockEvent
        )
    }

    var effectiveBlockCount: Int {
        max(summary.totalBlocksFound, canReadSavedMilestones ? dbBlockCount : 0)
    }

    private var canReadSavedMilestones: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        !isDemo && !devices.isEmpty && database != nil
        #else
        !isDemo
        #endif
    }

    private var visibleSavedBlock: AchievementEvent? {
        canReadSavedMilestones ? latestDbBlock : nil
    }

    var body: some View {
        let sum = summary
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(alignment: .center) {
                #if HASHFLEET_DESKTOP_ADAPTER
                HStack(spacing: 6) {
                    FleetOverviewSecondarySymbol(name: "cube.fill")
                        .fill(effectiveBlockCount > 0 ? Color.green : FleetTheme.accent)
                        .frame(width: 14, height: 14)
                    Text("BLOCKS & ACHIEVEMENTS")
                        .desktopTextAccessibility(id: "milestones.heading")
                }
                .font(FleetTheme.mono())
                .foregroundColor(effectiveBlockCount > 0 ? Color.green : FleetTheme.accent)
                #else
                Label("BLOCKS & ACHIEVEMENTS", systemImage: "cube.fill")
                    .font(FleetTheme.mono())
                    .fleetOverviewSecondaryForeground(effectiveBlockCount > 0 ? Color.green : FleetTheme.accent)
                #endif
                Spacer()
                if effectiveBlockCount > 0 {
                    Text("\(FleetFormat.integer(effectiveBlockCount)) FOUND")
                        .font(FleetTheme.mono(10))
                        .fleetOverviewSecondaryForeground(Color.green)
                        .fleetPillPadding()
                        #if HASHFLEET_DESKTOP_ADAPTER
                        .background { Capsule().fill(Color.green.opacity(0.14)) }
                        #else
                        .background(Color.green.opacity(0.14), in: Capsule())
                        #endif
                } else {
                    Text("SOLO MINING")
                        .font(FleetTheme.mono(10))
                        .fleetOverviewSecondaryForeground(FleetTheme.secondary)
                        .fleetPillPadding()
                        #if HASHFLEET_DESKTOP_ADAPTER
                        .background { Capsule().fill(FleetTheme.surface) }
                        #else
                        .background(FleetTheme.surface, in: Capsule())
                        #endif
                }
            }

            if effectiveBlockCount > 0 {
                // Celebratory Block Found Card
                blockFoundBanner(sum: sum)
            } else {
                // Searching for blocks status
                searchingContent(sum: sum)
            }

            // Navigation button to full Achievements timeline
            Button(action: { openAchievements() }, label: {
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopMeasuredControlLabel { achievementsLabel(hasBlocks: effectiveBlockCount > 0) }
                #else
                achievementsLabel(hasBlocks: effectiveBlockCount > 0)
                #endif
            })
            #if HASHFLEET_DESKTOP_ADAPTER
            .desktopMilestonesActionAccessibility(
                title: effectiveBlockCount > 0 ? "View all achievements and block proof" : "View achievements and best shares",
                id: "milestones.openAchievements"
            )
            .buttonStyle(.plain)
            #else
            .accessibilityIdentifier("milestones.openAchievements")
            #endif
        }
        .frame(maxHeight: fillsAvailableHeight ? .infinity : nil, alignment: .topLeading)
        .fleetCard(
            padding: 14,
            border: effectiveBlockCount > 0
                ? Color.green.opacity(0.4)
                : FleetTheme.comparisonBorder.opacity(0.25),
            borderWidth: effectiveBlockCount > 0 ? 1 : 0.5
        )
        #if HASHFLEET_DESKTOP_ADAPTER
        .task(id: canReadSavedMilestones) {
            await loadDbMilestones()
        }
        .onChange(of: latestBlockEvent?.id) {
            newBlockEventID = latestBlockEvent?.id
        }
        #else
        .task { await loadDbMilestones() }
        .onChange(of: latestBlockEvent?.id) { _, newID in
            guard let newID else { return }
            newBlockEventID = newID
        }
        #endif
    }

    private func achievementsLabel(hasBlocks: Bool) -> some View {
        HStack {
            Text(hasBlocks ? "View all achievements & block proof" : "View achievements & best shares")
                .fleetFont(.caption, weight: .semibold)
                .fleetOverviewSecondaryForeground(FleetTheme.accent)
            Spacer()
            #if HASHFLEET_DESKTOP_ADAPTER
            Text("›")
                .font(.caption2)
                .fleetOverviewSecondaryForeground(FleetTheme.secondary)
            #else
            Image(systemName: "chevron.right")
                .fleetFont(.caption2, weight: .bold)
                .fleetOverviewSecondaryForeground(FleetTheme.secondary)
            #endif
        }
        .padding(.top, 2)
    }

    private var fillsAvailableHeight: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        true
        #else
        FleetLayout.isMac
        #endif
    }

    @ViewBuilder
    func blockFoundBanner(sum: FleetMilestonesSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color.green.opacity(0.15))
                        .frame(width: 44, height: 44)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    FleetOverviewSecondarySymbol(name: "trophy.fill")
                        .fill(Color.green)
                        .frame(width: 22, height: 22)
                    #else
                    if reduceMotion {
                        Image(systemName: "trophy.fill")
                            .fleetFont(.title3)
                            .fleetOverviewSecondaryForeground(Color.green)
                    } else {
                        Image(systemName: "trophy.fill")
                            .fleetFont(.title3)
                            .fleetOverviewSecondaryForeground(Color.green)
                            .symbolEffect(.bounce, value: newBlockEventID)
                    }
                    #endif
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("Block Found!")
                        .fleetFont(.headline, weight: .bold)
                        .fleetOverviewSecondaryForeground(FleetTheme.ink)

                    if let miner = sum.latestBlockMinerName ?? visibleSavedBlock.flatMap({ devName(for: $0.minerId) }) {
                        Text("Mined by \(miner)")
                            .fleetFont(.subheadline)
                            .fleetOverviewSecondaryForeground(FleetTheme.secondary)
                    }
                }
                Spacer()
            }

            blockDetailRow(sum: sum)
        }
    }

    @ViewBuilder
    private func blockDetailRow(sum: FleetMilestonesSummary) -> some View {
        HStack(spacing: 12) {
            if let height = sum.latestBlockHeight ?? visibleSavedBlock?.blockHeight {
                VStack(alignment: .leading, spacing: 1) {
                    Text("HEIGHT")
                        .font(FleetTheme.mono(9))
                        .fleetOverviewSecondaryForeground(FleetTheme.secondary)
                    Text("#\(FleetFormat.blockHeight(height))")
                        .fleetFont(.body, weight: .bold, design: .monospaced)
                        .fleetOverviewSecondaryForeground(FleetTheme.ink)
                }
            }

            if let coin = sum.latestBlockCoin {
                VStack(alignment: .leading, spacing: 1) {
                    Text("COIN")
                        .font(FleetTheme.mono(9))
                        .fleetOverviewSecondaryForeground(FleetTheme.secondary)
                    Text(coin)
                        .fleetFont(.body, weight: .bold, design: .monospaced)
                        .fleetOverviewSecondaryForeground(FleetTheme.accent)
                }
            }

            if let date = sum.latestBlockDate ?? visibleSavedBlock?.timestamp {
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text("FOUND")
                        .font(FleetTheme.mono(9))
                        .fleetOverviewSecondaryForeground(FleetTheme.secondary)
                    Text(date.formatted(date: .abbreviated, time: .omitted))
                        .fleetFont(.caption, design: .monospaced)
                        .fleetOverviewSecondaryForeground(FleetTheme.secondary)
                }
            }
        }
        .padding(10)
        #if HASHFLEET_DESKTOP_ADAPTER
        .background { RoundedRectangle(cornerRadius: 10).fill(Color.green.opacity(0.08)) }
        #else
        .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        #endif
    }

    @ViewBuilder
    func searchingContent(sum: FleetMilestonesSummary) -> some View {
        HStack(spacing: 12) {
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetOverviewSecondarySymbol(name: "sparkles")
                .fill(FleetTheme.accent)
                .frame(width: 22, height: 22)
            #else
            Image(systemName: "sparkles")
                .fleetFont(.title2)
                .fleetOverviewSecondaryForeground(FleetTheme.accent)
                .frame(width: 38, height: 38)
                .background(FleetTheme.accent.opacity(0.1), in: Circle())
            #endif

            VStack(alignment: .leading, spacing: 2) {
                Text("\(FleetFormat.integer(0)) Blocks Found")
                    .fleetFont(.subheadline, weight: .semibold)
                        .fleetOverviewSecondaryForeground(FleetTheme.ink)
                if let best = sum.bestShareDisplay {
                    Text("Fleet best share: \(best)" + (sum.bestShareMinerName.map { " by \($0)" } ?? ""))
                        .fleetFont(.caption)
                        .fleetOverviewSecondaryForeground(FleetTheme.secondary)
                } else {
                    Text("Solo mining across \(sum.totalMiners) miners. Found blocks appear here.")
                        .fleetFont(.caption)
                        .fleetOverviewSecondaryForeground(FleetTheme.secondary)
                }
            }
            Spacer()
        }
    }

    private func devName(for id: String) -> String? {
        devices.first(where: { $0.id.uuidString == id })?.name
    }

    private func loadDbMilestones() async {
        guard canReadSavedMilestones else {
            dbBlockCount = 0
            latestDbBlock = nil
            return
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        guard let database else { return }
        #else
        let database = MinerTelemetryDatabase.shared
        #endif
        let dbBlocks = await database.getAllAchievements(eventType: "block_found", limit: 5)
        guard !Task.isCancelled else { return }
        dbBlockCount = dbBlocks.count
        latestDbBlock = dbBlocks.first
    }
}
