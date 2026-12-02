import HashFleetWatchCore
import SwiftUI

/// Fleet totals. Counts only fresh readings and says so when the total is partial.
struct FleetSummaryView: View {
    let store: WatchFleetStore

    var body: some View {
        // Freshness updates independently of the Watch's network polling.
        TimelineView(.periodic(from: .now, by: 5)) { context in
            SummaryContent(store: store, now: context.date)
        }
    }
}

private struct SummaryContent: View {
    let store: WatchFleetStore
    let now: Date

    var body: some View {
        let totals = FleetTotals(store: store, now: now)
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Fleet hashrate")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Spacer(minLength: 4)
                if store.isDemo { WatchDemoBadge() }
            }
            readings(totals)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 5)
    }

    private func readings(_ totals: FleetTotals) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            VStack(alignment: .leading, spacing: 2) {
                Text(hashrate(totals))
                    .font(.system(totals.hashrateReporters > 0 ? .title2 : .headline, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(totals.hashrateReporters > 0 ? Color.hashGold : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if totals.hashrateReporters > 0 && (totals.isHashratePartial || totals.isPartialFleet) {
                    Text("From \(totals.hashrateReporters) of \(totals.minerCount) miners")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Divider()
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 8) {
                    powerReading(totals)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    freshness(totals)
                        .fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 5) {
                    powerReading(totals)
                    freshness(totals)
                }
            }

            if !store.isDemo, let observedAt = oldestObservation {
                Text("Oldest reading \(WatchFormat.age(of: observedAt, now: now))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(totals))
        .accessibilityValue(oldestObservation.map { String($0.timeIntervalSince1970) } ?? "No readings")
        .accessibilityIdentifier("watch.summary")
        .privacySensitive()
    }

    private func powerReading(_ totals: FleetTotals) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 10, weight: .semibold))
                Text(totals.powerReporters > 0 ? power(totals) : "Power unavailable")
                    .font(.caption2.weight(.semibold).monospacedDigit())
            }
            .foregroundStyle(totals.powerReporters > 0 ? Color.primary : .secondary)
            if totals.powerReporters > 0 && (totals.isPowerPartial || totals.isPartialFleet) {
                Text("Power from \(totals.powerReporters) of \(totals.minerCount)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func freshness(_ totals: FleetTotals) -> some View {
        HStack(spacing: 4) {
            Image(systemName: totals.isPartialFleet ? "circle.dotted" : "checkmark.circle.fill")
                .font(.system(size: 10, weight: .semibold))
            Text("\(totals.currentCount)/\(totals.minerCount) current")
                .font(.caption2.weight(.semibold).monospacedDigit())
        }
        .foregroundStyle(totals.isPartialFleet ? Color.hashCaution : Color.hashPositive)
    }

    /// Advances only after every stored observation has advanced.
    private var oldestObservation: Date? {
        store.miners.compactMap { store.readings[$0.id]?.observedAt }.min()
    }

    private func hashrate(_ totals: FleetTotals) -> String {
        totals.hashrateReporters > 0 ? WatchFormat.hashrate(totals.hashrateGHs) : WatchFormat.notReported
    }

    private func power(_ totals: FleetTotals) -> String {
        totals.powerReporters > 0 ? WatchFormat.power(totals.powerWatts) : WatchFormat.notReported
    }

    private func accessibilityLabel(_ totals: FleetTotals) -> String {
        var parts = [
            "Fleet summary",
            "Hashrate: \(hashrate(totals))",
            "\(totals.currentCount) of \(totals.minerCount) miners current",
            "Power: \(power(totals))"
        ]
        if totals.hashrateReporters > 0 && (totals.isHashratePartial || totals.isPartialFleet) {
            parts.append("Hashrate from \(totals.hashrateReporters) of \(totals.minerCount) miners")
        }
        if totals.powerReporters > 0 && (totals.isPowerPartial || totals.isPartialFleet) {
            parts.append("Power from \(totals.powerReporters) of \(totals.minerCount) miners")
        }
        if !store.isDemo, let observedAt = oldestObservation {
            parts.append("Oldest reading \(WatchFormat.age(of: observedAt, now: now))")
        }
        return parts.joined(separator: ", ")
    }
}

/// The compact demo label stays alongside the readings and also stands on its own in VoiceOver.
struct WatchDemoBadge: View {
    var body: some View {
        Text("Demo")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.hashGold)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.hashGold.opacity(0.13), in: Capsule())
            .accessibilityLabel("Demo data. No miners are contacted.")
            .accessibilityIdentifier("watch.demoBanner")
    }
}
