#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

#if !HASHFLEET_DESKTOP_ADAPTER
extension MinerEndpointView {
    var scoreboardPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Best-share scoreboard", deviceName: device.name,
                                  symbol: "trophy", identifier: "endpoint.scoreboard.title")

                if let error = model.error {
                    readEndpointFailure(title: "Scoreboard read failed",
                                        guidance: "Check the miner’s connection, then retry the read.",
                                        reason: error, buttonTitles: ("Retry read", "Reading…"),
                                        identifier: "endpoint.scoreboard.failure") {
                        scoreboardRequestContext
                    }
                } else {
                    scoreboardRequest
                    scoreboardResult
                }

                readEndpointDetails(responseIdentifier: "endpoint.scoreboard.rawResponse", showsRawResponse: model.error == nil)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .fleetEditingScroll()
    }

    private var scoreboardRequestContext: some View {
        readEndpointRequestContext("\(endpoint.method) \(endpoint.path)",
                                   target: store.isDemo ? "Scoreboard reads are unavailable in demo mode." : "Target · \(device.address)",
                                   identifier: "endpoint.scoreboard")
    }

    private var scoreboardRequest: some View {
        readEndpointPanel {
            MinerToolCommand {
                scoreboardRequestContext
                readEndpointButton(title: "Read scoreboard", reloadTitle: "Read again", pendingTitle: "Reading…")
            }
        }
    }

    @ViewBuilder private var scoreboardResult: some View {
        if let entries = model.scoreboardEntries, !entries.isEmpty {
            readEndpointPanel {
                MinerScoreboardResults(rows: entries.map { MinerScoreboardRowValue(entry: $0) })
            }
        } else if !model.response.isEmpty {
            scoreboardStatus(hasRecognizedReply: model.scoreboardEntries != nil)
        }
    }

    private func scoreboardStatus(hasRecognizedReply: Bool) -> some View {
        let tint = hasRecognizedReply ? FleetTheme.accent : FleetTheme.warning
        return readEndpointStatus(
            title: hasRecognizedReply ? "No best shares yet" : "Scoreboard details unavailable",
            message: hasRecognizedReply
                ? "The miner returned an empty scoreboard."
                : "The firmware replied in an unrecognized format. Expand Raw response to inspect it.",
            symbol: hasRecognizedReply ? "trophy" : "doc.questionmark",
            tint: tint, identifier: "endpoint.scoreboard.status"
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, fill: FleetTheme.surface, border: tint.opacity(0.24), cornerRadius: 18)
    }
}
#endif

enum MinerScoreboardResponse {
    static func ranked(in data: Data) -> [MinerScoreboardEntry]? {
        (try? JSONDecoder().decode([MinerScoreboardEntry].self, from: data))?
            .sorted { $0.difficulty > $1.difficulty }
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    static func desktopRows(in data: Data) -> [MinerScoreboardRowValue]? {
        // This is a leaderboard, not a raw response reader. Bound rendering and keep
        // only difficulty, the reported share time and a recognized ticker in view state.
        guard data.count <= 1_048_576, let entries = ranked(in: data), entries.count <= 128 else { return nil }
        let locale = Locale(identifier: "en_US_POSIX")
        var rows: [MinerScoreboardRowValue] = []
        rows.reserveCapacity(entries.count)
        for entry in entries {
            // Do not pass a finite wire Double outside Decimal's range to the formatter.
            guard entry.difficulty.isFinite, entry.difficulty >= 0,
                  let difficulty = Decimal(string: String(entry.difficulty), locale: locale), !difficulty.isNaN,
                  difficulty > 0 || entry.difficulty == 0 else { return nil }
            let ticker = entry.coin?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            rows.append(MinerScoreboardRowValue(difficulty: difficulty, occurredAt: entry.occurredAt,
                                                coin: ticker.flatMap { MiningCoin(rawValue: $0)?.symbol }))
        }
        return rows
    }
    #endif
}

struct MinerScoreboardRowValue {
    #if HASHFLEET_DESKTOP_ADAPTER
    let difficulty: Decimal
    #else
    let difficulty: Double
    #endif
    let occurredAt: Date
    let coin: String?

    #if !HASHFLEET_DESKTOP_ADAPTER
    init(entry: MinerScoreboardEntry) {
        difficulty = entry.difficulty
        occurredAt = entry.occurredAt
        coin = entry.coin
    }
    #endif
}

struct MinerScoreboardResults: View {
    let rows: [MinerScoreboardRowValue]

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 9) {
            heading
            VStack(spacing: 0) { shareRows }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, fill: FleetTheme.surface, border: FleetTheme.separator, cornerRadius: 18)
        #else
        heading
        LazyVStack(spacing: 0) { shareRows }
        #endif
    }

    @ViewBuilder private var heading: some View {
        Text("Recorded best shares")
            .fleetFont(.headline)
            .fleetOverviewID("endpoint.scoreboard.results", heading: true)
        Text("Ranked by difficulty")
            .fleetFont(.caption)
            .fleetOverviewInk(FleetTheme.secondary)
    }

    private var shareRows: some View {
        ForEach(rows.indices, id: \.self) { index in
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetTheme.separator.frame(height: 1).desktopDecorativeArtwork()
            #else
            Divider().overlay(FleetTheme.separator)
            #endif
            ScoreboardShareRow(entry: rows[index], rank: index + 1)
        }
    }
}

private struct ScoreboardShareRow: View {
    let entry: MinerScoreboardRowValue
    let rank: Int

    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var textScale
    #else
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    private var identifier: String { "endpoint.scoreboard.share.\(rank)" }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: textScale >= FleetTypography.expandedTextScale, rowSpacing: 10, stackSpacing: 5) {
            rowContent
        }
        .padding(.vertical, 8)
        #else
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
            : AnyLayout(HStackLayout(spacing: 10))
        layout { rowContent }
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(identifier)
        #endif
    }

    @ViewBuilder private var rowContent: some View {
        HStack(spacing: 10) {
            rankLabel
            Text(MiningDifficultyFormat.short(entry.difficulty) ?? "Not reported")
                .fleetFont(.headline, design: .monospaced)
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetOverviewID("\(identifier).difficulty")
                #else
                .fixedSize(horizontal: false, vertical: true)
                #endif
            if let coin = entry.coin, !coin.isEmpty {
                Text(coin)
                    .fleetFont(.caption, weight: .medium)
                    .fleetOverviewInk(FleetTheme.secondary)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .fleetOverviewID("\(identifier).coin")
                    #else
                    .fixedSize(horizontal: false, vertical: true)
                    #endif
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        Text(entry.occurredAt.formatted(date: .abbreviated, time: .shortened))
            .fleetFont(.caption)
            .fleetOverviewInk(FleetTheme.secondary)
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetOverviewID("\(identifier).shareTime")
            #else
            .fixedSize(horizontal: false, vertical: true)
            #endif
    }

    private var rankLabel: some View {
        let tint = rank == 1 ? FleetTheme.accent : FleetTheme.secondary
        let fill = FleetTheme.accent.opacity(rank == 1 ? 0.13 : 0.06)
        return Text(rank.formatted())
            #if HASHFLEET_DESKTOP_ADAPTER
            .desktopTextAccessibility(id: "\(identifier).rank", spokenText: "Rank \(rank)")
            #endif
            .fleetFont(.caption, weight: .semibold, design: .monospaced)
            .fleetOverviewInk(tint)
            .padding(.horizontal, 8)
            .frame(minWidth: 32, minHeight: 28)
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetCard(padding: 0, fill: fill, border: .clear, cornerRadius: 8)
            #else
            .background(fill, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityLabel("Rank \(rank)")
            #endif
    }
}
