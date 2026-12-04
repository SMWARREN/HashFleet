import HashFleetWatchCore
import SwiftUI

struct FleetListView: View {
    let store: WatchFleetStore
    let discovery: WatchMinerDiscoveryController
    var onEnterDemo: () -> Void
    var onExitDemo: () -> Void
    @State private var showsDeleteAllConfirmation = false
    @State private var isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled

    var body: some View {
        List {
            if !store.isDemo && isLowPowerModeEnabled {
                LowPowerModeBanner()
            }

            if let storageError = store.storageError {
                Section {
                    Label(storageError, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(Color.hashCaution)
                        .accessibilityIdentifier("watch.storageError")
                }
            }

            if store.miners.isEmpty {
                Section {
                    EmptyFleetView(isDemo: store.isDemo)
                        .listRowBackground(WatchFleetCardBackground())
                    if !store.isDemo {
                        WatchDiscoveryControls(discovery: discovery, showsManualSetup: true)
                    } else {
                        WatchAddMinerLink()
                    }
                }
            } else {
                Section {
                    FleetSummaryView(store: store)
                        .listRowBackground(WatchFleetCardBackground())
                    ForEach(store.miners) { miner in
                        NavigationLink(value: WatchRoute.miner(miner.id)) {
                            MinerRowView(store: store, miner: miner)
                        }
                        .listRowBackground(
                            RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.hashPanel)
                        )
                        .accessibilityIdentifier("watch.miner.\(miner.id.uuidString)")
                    }
                }

                if hasFailures {
                    Section {
                        ConnectionGuidanceView(scope: allUnreachable ? .all : .some)
                    }
                }
            }

            if !store.isDemo && !store.miners.isEmpty {
                Section { WatchDiscoveryControls(discovery: discovery) }
            }
            actionsSection
            Section {
                NavigationLink(value: WatchRoute.help) {
                    Label("Connection & help", systemImage: "info.circle")
                }
                .accessibilityIdentifier("watch.help")
            }
        }
        .accessibilityIdentifier("watch.fleet")
        .navigationTitle("Hash Fleet")
        .navigationBarTitleDisplayMode(.inline)
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            isLowPowerModeEnabled = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .sheet(isPresented: $showsDeleteAllConfirmation) {
            WatchDeleteAllConfirmation(store: store, discovery: discovery)
        }
    }

    private var hasFailures: Bool {
        store.miners.contains { store.failures[$0.id] != nil }
    }

    private var allUnreachable: Bool {
        !store.miners.isEmpty && store.miners.allSatisfy { store.failures[$0.id] != nil }
    }

    @ViewBuilder
    private var actionsSection: some View {
        if store.isDemo {
            Section {
                Button("Exit demo", systemImage: "xmark.circle", action: onExitDemo)
                    .accessibilityIdentifier("watch.exitDemo")
            }
        } else {
            Section {
                if !store.miners.isEmpty {
                    Button {
                        Task { await store.refresh() }
                    } label: {
                        HStack(spacing: 8) {
                            ZStack {
                                Image(systemName: "arrow.clockwise")
                                    .opacity(store.isRefreshing ? 0 : 1)
                                ProgressView()
                                    .controlSize(.small)
                                    .opacity(store.isRefreshing ? 1 : 0)
                            }
                            .frame(width: 24, height: 24)
                            .accessibilityHidden(true)
                            Text("Refresh")
                                .font(.body)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .disabled(store.isRefreshing)
                    .accessibilityIdentifier("watch.refresh")
                    .accessibilityValue(store.isRefreshing ? "Refreshing" : "Ready")
                    .accessibilityHint("Reads each miner over Wi-Fi. Nothing on a miner is changed.")

                    WatchAddMinerLink()

                    Button(role: .destructive) {
                        showsDeleteAllConfirmation = true
                    } label: {
                        Label("Delete all miners", systemImage: "trash")
                            .foregroundStyle(.red)
                    }
                    .accessibilityIdentifier("watch.deleteAllMiners")
                }

                Button("Try demo", systemImage: "play.circle", action: onEnterDemo)
                    .accessibilityIdentifier("watch.demo")
            }
        }
    }
}

private struct WatchDeleteAllConfirmation: View {
    let store: WatchFleetStore
    let discovery: WatchMinerDiscoveryController

    @Environment(\.dismiss) private var dismiss
    @State private var reviewedMinerIDs: [UUID]
    @State private var errorMessage: String?

    init(store: WatchFleetStore, discovery: WatchMinerDiscoveryController) {
        self.store = store
        self.discovery = discovery
        _reviewedMinerIDs = State(initialValue: store.miners.map(\.id))
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 6) {
                        review
                        if let errorMessage {
                            Label(errorMessage, systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(Color.hashCaution)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("watch.deleteAll.error")
                                .id("watch.deleteAll.error")
                        }

                        Button("Cancel", role: .cancel) { dismiss() }
                            .buttonStyle(WatchDeleteActionStyle(isDestructive: false))
                            .accessibilityIdentifier("watch.deleteAll.cancel")
                        Button("Delete all", role: .destructive, action: deleteAll)
                            .buttonStyle(WatchDeleteActionStyle(isDestructive: true))
                            .disabled(reviewedMinerIDs.isEmpty)
                            .accessibilityIdentifier("watch.deleteAll.confirm")
                    }
                    .padding(.horizontal, 7)
                    .padding(.bottom, 5)
                }
                .accessibilityIdentifier("watch.deleteAll.page")
                .onChange(of: errorMessage) { _, message in
                    if message != nil { scroll.scrollTo("watch.deleteAll.error", anchor: .center) }
                }
            }
            .navigationTitle("Confirm")
            .navigationBarTitleDisplayMode(.inline)
            .containerBackground(.black, for: .navigation)
        }
        .tint(Color.hashPanel)
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label {
                reviewTitle
                    .font(.headline)
            } icon: {
                Image(systemName: "trash")
                    .foregroundStyle(.red)
                    .accessibilityHidden(true)
            }
            Text("This Watch only. Clears saved readings.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.hashPanel, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watch.deleteAll.review")
    }

    private var reviewTitle: Text {
        switch reviewedMinerIDs.count {
        case 0: Text("No miners to delete")
        case 1: Text("Delete 1 miner?")
        default: Text("Delete \(reviewedMinerIDs.count) miners?")
        }
    }

    private func deleteAll() {
        let currentMinerIDs = store.miners.map(\.id)
        guard currentMinerIDs == reviewedMinerIDs else {
            reviewedMinerIDs = currentMinerIDs
            errorMessage = "The fleet changed. Review the updated count."
            return
        }
        do {
            try store.removeAllMiners()
            discovery.fleetWasCleared()
            #if canImport(WatchKit)
            WKInterfaceDevice.current().play(.directionDown)
            #endif
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct WatchDeleteActionStyle: ButtonStyle {
    let isDestructive: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.footnote.weight(.semibold))
            .foregroundStyle(isDestructive ? Color.red : Color.primary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isDestructive ? Color.red.opacity(0.13) : Color.hashPanel, in: Capsule())
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.5)
    }
}

struct WatchAddMinerLink: View {
    var body: some View {
        NavigationLink(value: WatchRoute.add) {
            Label("Add miner", systemImage: "plus.circle")
        }
        .accessibilityIdentifier("watch.addMiner")
    }
}

private struct LowPowerModeBanner: View {
    var body: some View {
        Section {
            Label("Low Power Mode limits Wi-Fi. Turn it off in Control Center to scan.", systemImage: "battery.25")
                .font(.footnote)
                .foregroundStyle(Color.hashCaution)
                .accessibilityIdentifier("watch.lowPowerModeBanner")
        }
    }
}

private struct EmptyFleetView: View {
    let isDemo: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if isDemo { WatchDemoBadge() }
            VStack(alignment: .leading, spacing: 4) {
                Text("No miners yet")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.hashGold)
                Text("Scan over Wi-Fi or add a miner by address.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("watch.empty")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 5)
    }
}
