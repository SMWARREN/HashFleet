#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

struct PoolShareHistory: View {
    let stats: ConnectedAccountStats
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            #if HASHFLEET_DESKTOP_ADAPTER
            NetworkDesktopActionButton(title: "Share history", identifier: "poolHub.shareHistory",
                                       status: expanded ? "Expanded" : "Collapsed") { expanded.toggle() }
            #else
            Button {
                expanded.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text("Share history")
                        .fleetFont(.subheadline, weight: .semibold)
                    Spacer()
                    Image(systemName: expanded ? "chevron.down" : "chevron.forward")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .accessibilityIdentifier("poolHub.shareHistory")
            #endif

            if expanded {
                VStack(spacing: 8) {
                    if let shares = stats.shares {
                        InsightsRow("Shares", value: InsightsFormat.compact(shares))
                    }
                    if let best = stats.bestShare {
                        InsightsRow("Best share", value: InsightsFormat.compact(best))
                    }
                    if let bestEver = stats.bestEver {
                        InsightsRow("Best ever", value: InsightsFormat.compact(bestEver))
                    }
                    if let lastShare = stats.lastShare {
                        InsightsRow("Last share", value: lastShare.formatted(date: .abbreviated, time: .standard))
                    }
                }
                .fleetFont(.caption)
                .padding(.bottom, 6)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .accessibilityElement(children: .contain)
                #endif
                .accessibilityIdentifier("poolHub.shareHistoryDetails")
            }
        }
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
#Preview("Pool stats · demo") {
    let store = FleetStore(defaults: UserDefaults(suiteName: "app.hashfleet.pool-stats-preview")!)
    store.loadDemo()
    return NavigationStack {
        PoolStatsHubView(fleet: store)
    }
}
#endif
