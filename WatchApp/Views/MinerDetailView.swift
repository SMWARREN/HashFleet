import HashFleetWatchCore
import SwiftUI

struct MinerDetailView: View {
    let store: WatchFleetStore
    let minerID: UUID

    @Environment(\.dismiss) private var dismiss
    @State private var confirmingRemoval = false
    @State private var removalError: String?

    var body: some View {
        if let miner = store.miners.first(where: { $0.id == minerID }) {
            TimelineView(.periodic(from: .now, by: 5)) { context in
                content(for: MinerSnapshot(miner: miner, store: store, now: context.date), now: context.date)
            }
            .navigationTitle(miner.name)
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(
                "Remove \(miner.name)?",
                isPresented: $confirmingRemoval,
                titleVisibility: .visible
            ) {
                Button("Remove from Watch", role: .destructive) { remove(miner) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This only removes it from this Watch. The miner isn't changed.")
            }
        } else {
            ContentUnavailableView(
                "Miner removed",
                systemImage: "trash",
                description: Text("This miner is no longer on this Watch.")
            )
            .accessibilityIdentifier("watch.detail.missing")
        }
    }

    private func content(for snapshot: MinerSnapshot, now: Date) -> some View {
        List {
            Section {
                WatchMinerReadingCard(snapshot: snapshot, now: now)
                    .listRowBackground(WatchFleetCardBackground())
                if snapshot.hasFailure {
                    ConnectionGuidanceView(scope: .single)
                }
                if let reading = snapshot.reading {
                    hardwareCard(reading)
                    sharesCard(reading)
                }
            }

            connectionSection(snapshot)
            actionsSection
        }
        .accessibilityIdentifier("watch.detail")
        .privacySensitive()
    }

    private func hardwareCard(_ reading: WatchMinerReading) -> some View {
        WatchMinerDetailCard("Miner health", identifier: "watch.detail.health") {
            labeledValue("Mining", pauseText(reading.isMiningPaused))
            Divider()
            labeledValue("VR temperature", WatchFormat.temperature(reading.vrTemperatureC))
            Divider()
            labeledValue("Uptime", WatchFormat.uptime(reading.uptimeSeconds))
        }
    }

    private func sharesCard(_ reading: WatchMinerReading) -> some View {
        WatchMinerDetailCard("Shares", identifier: "watch.detail.shares") {
            WatchMinerMetricPair(
                first: WatchMinerMetric(title: "Accepted", value: WatchFormat.count(reading.acceptedShares)),
                second: WatchMinerMetric(title: "Rejected", value: WatchFormat.count(reading.rejectedShares))
            )
        }
    }

    private func connectionSection(_ snapshot: MinerSnapshot) -> some View {
        Section {
            WatchMinerDetailCard("Connection", identifier: "watch.detail.connection") {
                WatchMinerMetric(title: "Address", value: snapshot.miner.address)
                    .accessibilityIdentifier("watch.detail.address")
                if let reading = snapshot.reading {
                    Divider()
                    WatchMinerMetric(title: "Last read",
                                     value: reading.observedAt.formatted(date: .abbreviated, time: .shortened))
                        .accessibilityIdentifier("watch.detail.lastRead")
                }
            }
        }
    }

    @ViewBuilder
    private var actionsSection: some View {
        if !store.isDemo {
            Section {
                Button {
                    Task { await store.refresh() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .disabled(store.isRefreshing)
                .accessibilityIdentifier("watch.detail.refresh")

                Button("Remove", systemImage: "trash", role: .destructive) {
                    confirmingRemoval = true
                }
                .accessibilityIdentifier("watch.detail.remove")
                .accessibilityHint("Removes it from this Watch only")

                if let removalError {
                    Text(removalError)
                        .font(.footnote)
                        .foregroundStyle(Color.hashCaution)
                }
            }
        }
    }

    private func labeledValue(_ title: String, _ value: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(title)
                    .foregroundStyle(.secondary)
                    .fixedSize()
                Spacer(minLength: 0)
                Text(value)
                    .monospacedDigit()
                    .foregroundStyle(value == WatchFormat.notReported ? Color.secondary : Color.primary)
                    .fixedSize()
            }
            WatchMinerMetric(title: title, value: value)
        }
        .font(.caption)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(value)")
    }

    private func pauseText(_ paused: Bool?) -> String {
        switch paused {
        case .some(true): "Paused"
        case .some(false): "Running"
        case .none: WatchFormat.notReported
        }
    }

    private func remove(_ miner: WatchMiner) {
        do {
            try store.removeMiner(id: miner.id)
            dismiss()
        } catch {
            removalError = "Couldn't remove this miner. Try again."
        }
    }
}

private struct WatchMinerReadingCard: View {
    let snapshot: MinerSnapshot
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            status
            if let reading = snapshot.reading {
                let hashrate = WatchFormat.hashrate(reading.hashrateGHs)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hashrate")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(hashrate)
                        .font(.system(hashrate == WatchFormat.notReported ? .headline : .title2,
                                      design: .rounded, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(snapshot.status == .current && hashrate != WatchFormat.notReported
                                         ? Color.hashGold : Color.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("watch.detail.hashrate")

                Divider()
                WatchMinerMetricPair(
                    first: WatchMinerMetric(title: "Power", value: WatchFormat.power(reading.powerWatts)),
                    second: WatchMinerMetric(title: "Chip temp", value: WatchFormat.temperature(reading.chipTemperatureC))
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 5)
    }

    private var status: some View {
        let stacked = VStack(alignment: .leading, spacing: 4) {
            statusLabel
            observationLabel
        }
        return Group {
            if snapshot.reading == nil {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        statusLabel.fixedSize()
                        Spacer(minLength: 0)
                        observationLabel.fixedSize()
                    }
                    stacked
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(snapshot.status.title), \(observationText)")
        .accessibilityIdentifier("watch.detail.status")
    }

    private var statusLabel: some View {
        let tint = snapshot.status == .current ? Color.hashPositive : snapshot.status.tint
        return HStack(spacing: 4) {
            Image(systemName: snapshot.status.symbol)
                .font(.system(size: 10, weight: .semibold))
            Text(snapshot.status.title)
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(tint)
    }

    private var observationLabel: some View {
        Text(observationText)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var observationText: String {
        guard let reading = snapshot.reading else { return "No reading saved yet." }
        let age = WatchFormat.age(of: reading.observedAt, now: now)
        return snapshot.status == .current ? "Read \(age)" : "Saved \(age)"
    }
}

private struct WatchMinerMetric: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.footnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(value == WatchFormat.notReported ? Color.secondary : Color.primary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

private struct WatchMinerMetricPair: View {
    let first: WatchMinerMetric
    let second: WatchMinerMetric

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 9) {
                first.fixedSize(horizontal: true, vertical: false)
                    .frame(maxWidth: .infinity, alignment: .leading)
                second.fixedSize(horizontal: true, vertical: false)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 7) {
                first
                second
            }
        }
    }
}

private struct WatchMinerDetailCard<Content: View>: View {
    let title: String
    let identifier: String
    @ViewBuilder var content: Content

    init(_ title: String, identifier: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.identifier = identifier
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.hashGold)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(identifier)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 5)
        .listRowBackground(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.hashPanel))
    }
}
