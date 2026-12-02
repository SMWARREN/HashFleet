import HashFleetWatchCore
import SwiftUI

struct MinerRowView: View {
    let store: WatchFleetStore
    let miner: WatchMiner

    var body: some View {
        TimelineView(.periodic(from: .now, by: 5)) { context in
            RowContent(snapshot: MinerSnapshot(miner: miner, store: store, now: context.date), now: context.date)
        }
    }
}

private struct RowContent: View {
    let snapshot: MinerSnapshot
    let now: Date
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let metricLayout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 6))
        return VStack(alignment: .leading, spacing: 4) {
            metricLayout {
                Text(snapshot.miner.name)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(WatchFormat.hashrate(snapshot.reading?.hashrateGHs))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(snapshot.status == .current ? Color.hashGold : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Label(statusText, systemImage: snapshot.status.symbol)
                .font(.caption2)
                .foregroundStyle(snapshot.status == .current ? Color.hashPositive : snapshot.status.tint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spokenLabel)
        .privacySensitive()
    }

    private var statusText: String {
        guard let reading = snapshot.reading else { return snapshot.status.title }
        let age = WatchFormat.age(of: reading.observedAt, now: now)
        switch snapshot.status {
        case .unreachable: return "Can't reach. Saved \(age)"
        case .stale: return "Stale, \(age)"
        case .current, .notChecked: return age.capitalizedFirst
        }
    }

    private var spokenLabel: String {
        var parts = [snapshot.miner.name, "hashrate \(WatchFormat.hashrate(snapshot.reading?.hashrateGHs))"]
        parts.append(statusText)
        return parts.joined(separator: ", ")
    }
}

extension String {
    fileprivate var capitalizedFirst: String {
        prefix(1).uppercased() + dropFirst()
    }
}
