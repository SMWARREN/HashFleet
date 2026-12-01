import SwiftUI
import HashFleetCore

extension MinerEndpointView {
    var scoreboardPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                MinerToolMasthead(title: "Best-share scoreboard", deviceName: device.name,
                                  symbol: "trophy", identifier: "endpoint.scoreboard.title")

                if let error = model.error {
                    readEndpointFailure(title: "Scoreboard read failed",
                                        guidance: "Check the miner’s connection, then retry the read.",
                                        reason: error, retryTitle: "Retry read", pendingTitle: "Reading…",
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
                Text("Recorded best shares")
                    .fleetFont(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("endpoint.scoreboard.results")
                Text("Ranked by difficulty")
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                LazyVStack(spacing: 0) {
                    ForEach(entries.indices, id: \.self) { index in
                        Divider().overlay(FleetTheme.separator)
                        ScoreboardShareRow(entry: entries[index], rank: index + 1)
                    }
                }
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

private struct ScoreboardShareRow: View {
    let entry: MinerScoreboardEntry
    let rank: Int

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            HStack(spacing: 10) {
                Text(rank.formatted())
                    .fleetFont(.caption, weight: .semibold, design: .monospaced)
                    .foregroundStyle(rank == 1 ? FleetTheme.accent : FleetTheme.secondary)
                    .padding(.horizontal, 8)
                    .frame(minWidth: 32, minHeight: 28)
                    .background(FleetTheme.accent.opacity(rank == 1 ? 0.13 : 0.06), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("Rank \(rank)")
                Text(FleetFormat.difficulty(entry.difficulty))
                    .fleetFont(.headline, design: .monospaced)
                    .fixedSize(horizontal: false, vertical: true)
                if let coin = entry.coin, !coin.isEmpty {
                    Text(coin)
                        .fleetFont(.caption, weight: .medium)
                        .foregroundStyle(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(entry.occurredAt.formatted(date: .abbreviated, time: .shortened))
                .fleetFont(.caption)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("endpoint.scoreboard.share.\(rank)")
    }
}
