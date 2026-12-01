import HashFleetWatchCore
import SwiftUI

struct WatchHelpView: View {
    var body: some View {
        List {
            Section {
                introduction
                    .listRowBackground(WatchFleetCardBackground())

                WatchHelpTopic(title: "Connection issues", symbol: "wifi.exclamationmark") {
                    Text("Reconnect to Wi-Fi and tap Refresh. Cellular can’t reach private home networks.")
                    Text("“Can’t reach” means your Watch couldn’t connect. Check the miner directly.")
                        .accessibilityIdentifier("watch.help.connectionDetails")
                }

                WatchHelpTopic(title: "Reading freshness", symbol: "clock") {
                    Text(refreshTiming)
                    Text(savedReadingDetails)
                        .accessibilityIdentifier("watch.help.readingDetails")
                }

                WatchHelpTopic(title: "Find & add miners", symbol: "plus.magnifyingglass") {
                    Text("An empty fleet looks for compatible AxeOS miners and saves what it finds. Keep Hash Fleet open. Tap Scan for miners to retry.")
                    Text("The scan checks one local IPv4 block on port 80. For another subnet or port, enter the reachable local address with Add miner.")
                    Text("The Watch needs an endpoint it can read without credentials.")
                    Text("To import from iPhone, open App settings and choose Apple Watch.")
                        .accessibilityIdentifier("watch.help.setupDetails")
                }

                WatchHelpTopic(title: "Privacy", symbol: "lock.shield") {
                    Text("Hash Fleet reads miner data without changing settings.")
                    Text("Removing a miner clears its entry and readings from this Watch.")
                        .accessibilityIdentifier("watch.help.privacyDetails")
                }
            }
        }
        .navigationTitle("Help")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("watch.help.page")
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "wifi")
                    .font(.system(size: 12, weight: .semibold))
                    .accessibilityHidden(true)
                Text("Connect over Wi-Fi")
                    .font(.headline)
            }
            .foregroundStyle(Color.hashGold)
            Text("Join your miners’ network. Your iPhone can be off.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watch.help.intro")
    }

    private var refreshTiming: String {
        let seconds = WatchFleetPolling.interval.components.seconds
        return "Open Hash Fleet or tap Refresh. Auto-refresh waits about \(seconds) seconds between passes and pauses in the background."
    }

    private var savedReadingDetails: String {
        let seconds = Int(WatchMinerReading.freshnessInterval)
        return "Readings go stale after \(seconds) seconds. Failed reads keep the last saved value and time."
    }
}

private struct WatchHelpTopic<Content: View>: View {
    let title: String
    let symbol: String
    @ViewBuilder var content: Content
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: symbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.hashGold)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.footnote.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))

            if isExpanded {
                VStack(alignment: .leading, spacing: 7) {
                    content
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 4)
            }
        }
        .listRowInsets(EdgeInsets(top: 1, leading: 13, bottom: 1, trailing: 13))
        .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(Color.hashPanel))
    }
}
