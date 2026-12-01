import HashFleetWatchCore
import SwiftUI

/// Keeps automatic discovery visible on the fleet and opens the dedicated view for manual scans.
struct WatchDiscoveryControls: View {
    let discovery: WatchMinerDiscoveryController
    var showsManualSetup = false

    var body: some View {
        if discovery.isScanning {
            WatchScanProgress(discovery: discovery)
            WatchStopScanButton(discovery: discovery)
        } else {
            WatchScanResult(discovery: discovery)
            NavigationLink(value: WatchRoute.scan) {
                Label("Scan for miners", systemImage: "wifi")
            }
            .accessibilityIdentifier("watch.discovery.scan")
            .accessibilityHint("Scans the Watch’s local Wi-Fi and saves compatible miners.")
        }
        if showsManualSetup { WatchAddMinerLink() }
        WatchScanNotes(discovery: discovery)
    }
}

struct WatchScanView: View {
    let discovery: WatchMinerDiscoveryController
    let store: WatchFleetStore

    @Environment(\.dismiss) private var dismiss
    @State private var hasStarted = false

    var body: some View {
        List {
            if discovery.isScanning {
                WatchScanProgress(discovery: discovery)
                WatchStopScanButton(discovery: discovery)
                WatchScanNotes(discovery: discovery)
            } else if hasStarted {
                WatchScanResult(discovery: discovery)
                WatchScanNotes(discovery: discovery)

                if discovery.outcome == .completed && discovery.foundCount > 0 && !discovery.reachedTimeLimit {
                    primaryAction("View fleet", symbol: "square.grid.2x2", identifier: "watch.discovery.viewFleet") {
                        dismiss()
                    }
                } else {
                    primaryAction("Scan again", symbol: "arrow.clockwise", identifier: "watch.discovery.scanAgain") {
                        discovery.start(store: store)
                    }
                }
                WatchAddMinerLink()
            }
        }
        .navigationTitle("Scan")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("watch.discovery.page")
        .task {
            guard !hasStarted else { return }
            hasStarted = true
            discovery.start(store: store)
        }
    }

    private func primaryAction(
        _ title: LocalizedStringKey,
        symbol: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.footnote.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 32)
                .foregroundStyle(.black)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.hashGold)
        .listRowBackground(Color.clear)
        .accessibilityIdentifier(identifier)
    }
}

private struct WatchScanProgress: View {
    let discovery: WatchMinerDiscoveryController

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label("Finding miners", systemImage: "wifi")
                .font(.headline)
                .foregroundStyle(Color.hashGold)
            if discovery.totalHosts > 0 {
                ProgressView(value: Double(discovery.completedHosts), total: Double(discovery.totalHosts))
                    .tint(Color.hashGold)
                    .accessibilityHidden(true)
                Text("\(discovery.completedHosts) of \(discovery.totalHosts) addresses checked")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Text(discovery.foundCount == 1 ? "1 miner found" : "\(discovery.foundCount) miners found")
                    .font(.footnote.weight(.semibold).monospacedDigit())
            } else {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                        .accessibilityHidden(true)
                    Text("Checking local Wi-Fi…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 3)
        .listRowBackground(WatchFleetCardBackground())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watch.discovery.progress")
    }
}

private struct WatchStopScanButton: View {
    let discovery: WatchMinerDiscoveryController

    var body: some View {
        Button("Stop search", systemImage: "stop.circle") { discovery.cancel() }
            .listRowBackground(RoundedRectangle(cornerRadius: 14).fill(Color.hashPanel))
            .accessibilityIdentifier("watch.discovery.stop")
    }
}

private struct WatchScanResult: View {
    let discovery: WatchMinerDiscoveryController

    var body: some View {
        if let outcome = discovery.outcome, let message = discovery.message {
            let appearance = appearance(for: outcome)
            VStack(alignment: .leading, spacing: 5) {
                Label(appearance.title, systemImage: appearance.symbol)
                    .font(.headline)
                    .foregroundStyle(appearance.tint)
                if outcome == .stopped {
                    Text("Your Watch kept its saved miners.")
                } else if outcome == .completed && discovery.foundCount == 0 {
                    Text("Check Wi-Fi and make sure your miners are reachable.")
                } else {
                    Text(message)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 3)
            .listRowBackground(WatchFleetCardBackground())
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("watch.discovery.result")
        }
    }

    private func appearance(for outcome: WatchMinerDiscoveryController.Outcome) -> (title: LocalizedStringKey, symbol: String, tint: Color) {
        switch outcome {
        case .completed where discovery.foundCount == 0:
            ("No miners found", "magnifyingglass", .hashGold)
        case .completed:
            ("Scan complete", "checkmark.circle.fill", .hashPositive)
        case .stopped:
            ("Search stopped", "stop.circle", .hashGold)
        case .paused:
            ("Search paused", "pause.circle", .hashGold)
        case .couldNotSave:
            ("Couldn’t save miners", "exclamationmark.triangle.fill", .hashCaution)
        case .failed(.noLocalWiFi):
            ("Wi-Fi needed", "wifi.exclamationmark", .hashCaution)
        case .failed(.lowPowerMode):
            ("Low Power Mode", "battery.25", .hashCaution)
        case .failed:
            ("Couldn’t scan", "exclamationmark.triangle.fill", .hashCaution)
        }
    }
}

private struct WatchScanNotes: View {
    let discovery: WatchMinerDiscoveryController

    var body: some View {
        if discovery.isPartialSubnet && (discovery.isScanning || discovery.outcome == .completed) {
            Label("Only this Watch’s local address block is scanned. Use Add miner for other local addresses.", systemImage: "network")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        if discovery.reachedTimeLimit && discovery.outcome == .completed {
            Label("Time limit reached. Results may be incomplete.", systemImage: "clock")
                .font(.caption)
                .foregroundStyle(Color.hashCaution)
        }
    }
}
