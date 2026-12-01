import HashFleetWatchCore
import SwiftUI
#if canImport(WatchKit)
import WatchKit
#endif

/// Reviews the miner names and addresses received through WatchConnectivity before saving them on the Watch.
struct WatchSetupInboxView: View {
    let transfer: WatchFleetSetupTransfer
    let store: WatchFleetStore
    let onFinished: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var errorMessage: String?
    @State private var isImporting = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(spacing: 8) {
                        introduction

                        ForEach(transfer.miners) { miner in
                            minerRow(miner)
                        }

                        if let errorMessage {
                            importError(errorMessage)
                                .id("watch.setup.error")
                        }

                        actions
                    }
                    .padding(.horizontal, 7)
                    .padding(.bottom, 4)
                }
                .accessibilityIdentifier("watch.setup.page")
                .onChange(of: errorMessage) { _, message in
                    if message != nil { scroll.scrollTo("watch.setup.error", anchor: .top) }
                }
            }
            .navigationTitle("Import")
            .navigationBarTitleDisplayMode(.inline)
            .containerBackground(.black, for: .navigation)
            .interactiveDismissDisabled()
        }
        .tint(Color.hashPanel)
    }

    private var introduction: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label("From your iPhone", systemImage: "applewatch.and.arrow.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.hashGold)
            Text(transfer.miners.count == 1 ? "1 miner to review" : "\(transfer.miners.count) miners to review")
                .font(.headline)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { WatchFleetCardBackground() }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watch.setup.summary")
    }

    private func minerRow(_ miner: WatchMiner) -> some View {
        HStack(alignment: .top, spacing: 8) {
            if !typeSize.isAccessibilitySize {
                Image(systemName: "cpu")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.hashGold)
                    .frame(width: 24, height: 24)
                    .background(Color.hashGold.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(miner.name)
                    .font(.footnote.weight(.semibold))
                Text(displayAddress(miner.address))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(miner.address)
                changeLabel(for: miner)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Color.hashGold)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.hashPanel, in: RoundedRectangle(cornerRadius: 13))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watch.setup.miner")
        .privacySensitive()
    }

    private func displayAddress(_ address: String) -> String {
        let defaultScheme = "http://"
        return address.hasPrefix(defaultScheme) ? String(address.dropFirst(defaultScheme.count)) : address
    }

    private func changeLabel(for miner: WatchMiner) -> Text {
        guard let existing = store.miners.first(where: { $0.address == miner.address }) else {
            return Text("New miner")
        }
        if existing.name == miner.name { return Text("Already on Watch") }
        return Text("Renames \(existing.name)")
    }

    private func importError(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label("Couldn’t import", systemImage: "exclamationmark.triangle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.hashCaution)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.hashPanel, in: RoundedRectangle(cornerRadius: 13))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("watch.setup.error")
    }

    private var actions: some View {
        VStack(spacing: 4) {
            Button(action: importMiners) {
                Label {
                    if isImporting {
                        Text("Importing…")
                    } else if transfer.miners.count == 1 {
                        Text("Import 1 miner")
                    } else {
                        Text("Import \(transfer.miners.count) miners")
                    }
                } icon: {
                    Image(systemName: "square.and.arrow.down")
                        .accessibilityHidden(true)
                }
                .font(.body.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 36)
                .foregroundStyle(.black)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.hashGold)
            .disabled(isImporting)
            .accessibilityIdentifier("watch.setup.import")

            Button("Not now", role: .cancel, action: onFinished)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(minHeight: 44)
                .buttonStyle(.plain)
                .accessibilityIdentifier("watch.setup.cancel")
        }
        .padding(.top, 2)
    }

    private func importMiners() {
        isImporting = true
        do {
            _ = try store.importMiners(transfer.miners, updateExisting: true)
            #if canImport(WatchKit)
            WKInterfaceDevice.current().play(.success)
            #endif
            onFinished()
        } catch WatchFleetStoreError.limitReached {
            errorMessage = "This Watch holds up to \(WatchFleetLimits.maximumMiners) miners. Remove a miner or send fewer from iPhone."
            isImporting = false
        } catch {
            errorMessage = error.localizedDescription
            isImporting = false
        }
    }
}
