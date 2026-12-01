import SwiftUI

/// Local Wi-Fi discovery results and empty states for AddMinerView.
extension AddMinerView {
    func scanProgress(hostCount: Int) -> some View {
        VStack(spacing: 10) {
            AddMinerScanRadar(probedHosts: discovery.probedHosts, hostCount: hostCount,
                              candidatesCount: discovery.candidates.count, isRescanning: discovery.isRescanning)
            discoveryActionLayout {
                Button("Stop Scan", systemImage: "stop.fill", role: .cancel) {
                    FleetHaptics.light()
                    discovery.cancel()
                }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .accessibilityIdentifier("addMiner.discoveryCancel")

                if !discovery.candidates.isEmpty {
                    addAllButton
                }
            }
        }
        .fleetCard(padding: 10, fill: FleetTheme.accent.opacity(0.05),
                   border: FleetTheme.accent.opacity(0.26), cornerRadius: 14)
    }

    @ViewBuilder
    var discoveryContent: some View {
        switch discovery.state {
        case .idle:
            EmptyView()
        case .scanning:
            // Progress (radar, checked count, found count, Cancel) is one row in the scan card.
            // Below it, only the miners found so far, which can be added while scanning.
            if !discovery.candidates.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("You can add these while the scan continues.")
                        .fleetFont(.footnote)
                        .foregroundStyle(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    discoveryList(discovery.candidates)
                }
            }
        case .results:
            VStack(alignment: .leading, spacing: 10) {
                let count = discovery.candidates.count
                let added = discovery.candidates.filter { addedAddresses.contains($0.address) }.count
                discoveryStatus(
                    title: count == 1 ? "1 miner found" : "\(count) miners found",
                    message: "Add miners individually, or add all and return to Overview.",
                    symbol: "checkmark.circle.fill", tint: FleetTheme.positive
                )
                if added > 0 {
                    Text("\(added) already in your fleet")
                        .fleetFont(.caption, weight: .medium)
                        .foregroundStyle(FleetTheme.positive)
                        .accessibilityIdentifier("addMiner.discoveryAddedCount")
                }
                discoveryActionLayout {
                    Button("Rescan Wi-Fi", systemImage: "arrow.clockwise", action: startDiscovery)
                        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                        .disabled(!localNetwork.isGranted)
                        .accessibilityIdentifier("addMiner.discoveryStart")
                    addAllButton
                }
                discoveryList(discovery.candidates)
            }
            .onAppear {
                #if os(iOS)
                    UIAccessibility.post(
                        notification: .announcement,
                        argument: "Found \(discovery.candidates.count) compatible \(discovery.candidates.count == 1 ? "miner" : "miners"). Tap each miner you want to add."
                    )
                #endif
            }
        case .noResults:
            discoveryEmptyState(
                title: "No compatible miners found",
                message: FleetDeviceCopy.current.discoveryEmptyMessage
            )
        case .unavailable(let message):
            discoveryEmptyState(
                title: "Wi-Fi scan unavailable",
                message:
                    message + "\n\nThings to check: Wi-Fi is on, no VPN is active, and " +
                    "\(FleetDeviceCopy.hostSettingsAppName) › Privacy & Security › Local Network allows Hash Fleet."
            )
        }
    }

    /// Adds every discovered miner in one step, skipping ones already in the fleet.
    var addAllButton: some View {
        let remaining = discovery.candidates.filter { !addedAddresses.contains($0.address) }.count
        return Button {
            if remaining == 0 && !addedAddresses.isEmpty {
                FleetHaptics.success()
                #if os(iOS)
                FleetWatchSetupCoordinator.syncIfPossible(devices: store.devices, isDemo: store.isDemo)
                #endif
                dismiss()
            } else if remaining > 0 {
                FleetHaptics.medium()
                addAllDiscovered()
            } else {
                FleetHaptics.warning()
            }
        } label: {
            Label(remaining == 0 ? "Return to Overview" : "Add all (\(remaining))",
                  systemImage: remaining == 0 ? "checkmark.circle.fill" : "plus.circle.fill")
                .frame(maxWidth: .infinity, minHeight: 24)
        }
        .buttonStyle(FleetPrimaryButtonStyle(tone: remaining == 0 ? .secondary : .accent, size: .compact, fullWidth: true))
        .disabled(!localNetwork.isGranted || (remaining == 0 && addedAddresses.isEmpty))
        .accessibilityIdentifier("addMiner.addAll")
        .accessibilityHint("Adds every miner found without changing their settings.")
    }

    /// Rows for found miners, grouped by model once the scan has finished. During a scan the
    /// list is flat and ordered by address; later discoveries keep slotting into place.
    @ViewBuilder
    private func discoveryList(_ candidates: [MinerDiscoveryCandidate]) -> some View {
        let groups = MinerDiscoveryGrouping.groups(for: candidates)
        if groups.count <= 1 {
            ForEach(candidatesSorted(candidates), content: discoveryRow)
        } else {
            ForEach(Array(groups.enumerated()), id: \.element.title) { _, group in
                Text(group.title)
                    .fleetFont(.caption, weight: .semibold, design: .monospaced)
                    .foregroundStyle(FleetTheme.secondary)
                    .padding(.top, 6)
                    .accessibilityIdentifier("addMiner.discoveryGroup.\(group.title)")
                ForEach(group.candidates, content: discoveryRow)
            }
        }
    }

    private func candidatesSorted(_ candidates: [MinerDiscoveryCandidate]) -> [MinerDiscoveryCandidate] {
        MinerDiscoveryService.sorted(candidates)
    }

    @ViewBuilder
    private func discoveryRow(_ candidate: MinerDiscoveryCandidate) -> some View {
        let isAdded = addedAddresses.contains(candidate.address)
        Button {
            FleetHaptics.light()
            addMiner(candidate)
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(candidate.name)
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text([candidate.model, candidate.detectedFamily, candidate.address]
                        .compactMap { $0 }.joined(separator: " · "))
                        .fleetFont(.caption, design: .monospaced)
                        .foregroundStyle(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isAdded ? "checkmark" : "plus")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(isAdded ? FleetTheme.positive : FleetTheme.accent)
                    .frame(width: 34, height: 34)
                    .background((isAdded ? FleetTheme.positive : FleetTheme.accent).opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
            }
            .fleetCard(padding: 10, border: FleetTheme.separator, cornerRadius: 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isAdded || !localNetwork.isGranted)
        .accessibilityIdentifier("addMiner.discoveryResult.\(candidate.address)")
        .accessibilityValue(isAdded ? "Added" : "Not added")
        .accessibilityHint(
            isAdded
                ? "Already in your fleet."
                : "Adds this miner without changing its settings. The list stays open."
        )
    }

    private var discoveryActionLayout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
    }

    private func discoveryStatus(title: String, message: String, symbol: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("addMiner.discoveryOutcome")
                Text(message)
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fleetCard(padding: 11, border: tint.opacity(0.27), cornerRadius: 14)
    }

    func discoveryEmptyState(title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            discoveryStatus(title: title, message: message, symbol: "wifi.exclamationmark", tint: FleetTheme.warning)
            discoveryActionLayout {
                Button("Try again", systemImage: "arrow.clockwise", action: startDiscovery)
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .accessibilityIdentifier("addMiner.discoveryRetry")
                .disabled(!localNetwork.isGranted)
                #if os(iOS)
                    Button("Open Settings", systemImage: "gear") {
                        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                        UIApplication.shared.open(url)
                    }
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                    .accessibilityLabel("Open Local Network Settings")
                    .accessibilityIdentifier("addMiner.discoverySettings")
                #endif
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("addMiner.discoveryEmpty")
    }
}
