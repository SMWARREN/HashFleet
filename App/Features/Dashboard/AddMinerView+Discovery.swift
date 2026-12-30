#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

/// Local Wi-Fi discovery results and empty states for AddMinerView.
extension AddMinerView {
    #if !HASHFLEET_DESKTOP_ADAPTER
    var discoveryCard: some View {
        discoveryCard(stretchesVertically: false)
    }

    func discoveryCard(stretchesVertically: Bool, compactAccess: Bool = false) -> some View {
        let presentsAccess = !localNetwork.isGranted && !discovery.isScanning
        let centersDescription = stretchesVertically && discovery.state == .idle
        return VStack(alignment: .leading, spacing: 14) {
            if presentsAccess {
                localNetworkAccessContent(stretchesVertically: centersDescription, compact: compactAccess)
            } else {
                sectionHeading("Find miners on Wi-Fi", symbol: "wifi")
            }
            if !presentsAccess && discovery.state == .idle {
                if centersDescription { Spacer(minLength: 0) }
                nearbyMinerScanDescription
                    .multilineTextAlignment(centersDescription ? .center : .leading)
                    .frame(maxWidth: centersDescription ? 310 : .infinity, alignment: centersDescription ? .center : .leading)
                    .frame(maxWidth: .infinity, alignment: centersDescription ? .center : .leading)
                if centersDescription { Spacer(minLength: 0) }
            }

            if case let .scanning(hostCount) = discovery.state {
                scanProgress(hostCount: hostCount)
            } else if localNetwork.isGranted && discovery.state == .idle {
                Button(action: startDiscovery) {
                    Label("Scan nearby miners", systemImage: "wifi")
                }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .accessibilityIdentifier("addMiner.discoveryStart")
            }

            discoveryContent
            if let discoveryAddError {
                Label(discoveryAddError, systemImage: "exclamationmark.circle.fill")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("addMiner.bulkError")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: stretchesVertically ? .infinity : nil, alignment: .topLeading)
        .fleetCard(padding: compactAccess ? 12 : 16,
                   border: presentsAccess ? FleetTheme.accent.opacity(0.28) : FleetTheme.ink.opacity(0.10),
                   cornerRadius: 20)
        // Keep the card itself discoverable without allowing its identifier to replace the
        // identifiers of the scan button, cancel button, and result rows in the AX tree.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("addMiner.discoveryCard")
    }
    #else
    var desktopDiscoveryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Find miners on your network").fleetFont(.headline, weight: .semibold)
                .desktopSidebarText(id: "addMiner.discoveryHeading", isHeading: true)
            if discoveryAllowed {
                if case let .scanning(hostCount) = discovery.state {
                    scanProgress(hostCount: hostCount)
                } else if discovery.state == .idle {
                    Text("Find compatible miners on this local network. Scanning does not change miner settings.")
                        .fleetFont(.footnote).foregroundColor(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    desktopDiscoveryAction("Scan nearby miners", id: "addMiner.discoveryStart", action: startDiscovery)
                }
                discoveryContent
                if let discoveryAddError {
                    Text(discoveryAddError).fleetFont(.footnote).foregroundColor(FleetTheme.warning)
                        .desktopSidebarText(id: "addMiner.bulkError")
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("This offline preview cannot discover or connect to miners.")
                    .fleetFont(.footnote).foregroundColor(FleetTheme.secondary)
                    .desktopSidebarText(id: "addMiner.offlineDiscovery")
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 16, border: FleetTheme.ink.opacity(0.10), cornerRadius: 20)
        .fleetOverviewID("addMiner.discoveryCard")
    }
    #endif

    func scanProgress(hostCount: Int) -> some View {
        VStack(spacing: 10) {
            AddMinerScanRadar(probedHosts: discovery.probedHosts, hostCount: hostCount,
                              candidatesCount: discovery.candidates.count, isRescanning: discovery.isRescanning)
            discoveryActions {
                #if HASHFLEET_DESKTOP_ADAPTER
                desktopDiscoveryAction("Stop Scan", id: "addMiner.discoveryCancel", action: discovery.cancel)
                #else
                Button("Stop Scan", systemImage: "stop.fill", role: .cancel) {
                    FleetHaptics.light()
                    discovery.cancel()
                }
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                .accessibilityIdentifier("addMiner.discoveryCancel")
                #endif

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
                        .fleetOverviewInk(FleetTheme.secondary)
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
                        .fleetOverviewInk(FleetTheme.positive)
                        .fleetOverviewID("addMiner.discoveryAddedCount")
                }
                discoveryActions {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    desktopDiscoveryAction("Rescan local network", id: "addMiner.discoveryStart", action: startDiscovery)
                    #else
                    Button("Rescan Wi-Fi", systemImage: "arrow.clockwise", action: startDiscovery)
                        .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact, fullWidth: true))
                        .disabled(!localNetwork.isGranted)
                        .accessibilityIdentifier("addMiner.discoveryStart")
                    #endif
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
            #if HASHFLEET_DESKTOP_ADAPTER
            discoveryEmptyState(title: "Local scan unavailable", message: message)
            #else
            discoveryEmptyState(
                title: "Wi-Fi scan unavailable",
                message:
                    message + "\n\nThings to check: Wi-Fi is on, no VPN is active, and " +
                    "\(FleetDeviceCopy.hostSettingsAppName) › Privacy & Security › Local Network allows Hash Fleet."
            )
            #endif
        }
    }

    /// Adds every discovered miner in one step, skipping ones already in the fleet.
    var addAllButton: some View {
        let remaining = discovery.candidates.filter { !addedAddresses.contains($0.address) }.count
        let title = remaining == 0 ? "Return to Overview" : "Add all (\(remaining))"
        return Button {
            if remaining == 0 && !addedAddresses.isEmpty {
                FleetHaptics.success()
                completeDiscovery()
            } else if remaining > 0 {
                FleetHaptics.medium()
                addAllDiscovered()
            } else {
                FleetHaptics.warning()
            }
        } label: {
            #if HASHFLEET_DESKTOP_ADAPTER
            Text(title)
            #else
            Label(title,
                  systemImage: remaining == 0 ? "checkmark.circle.fill" : "plus.circle.fill")
                .frame(maxWidth: .infinity, minHeight: 24)
            #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .desktopSidebarControl(title, id: "addMiner.addAll", help: "Adds every miner found without changing their settings.")
        .frame(minHeight: 44)
        #else
        .buttonStyle(FleetPrimaryButtonStyle(tone: remaining == 0 ? .secondary : .accent, size: .compact, fullWidth: true))
        .accessibilityIdentifier("addMiner.addAll")
        .accessibilityHint("Adds every miner found without changing their settings.")
        #endif
        .disabled(!discoveryAllowed || (remaining == 0 && addedAddresses.isEmpty))
    }

    /// Rows for found miners, grouped by model once the scan has finished. During a scan the
    /// list is flat and ordered by address; later discoveries keep slotting into place.
    @ViewBuilder
    private func discoveryList(_ candidates: [MinerDiscoveryCandidate]) -> some View {
        let groups = MinerDiscoveryGrouping.groups(for: candidates)
        if groups.count <= 1 {
            ForEach(candidatesSorted(candidates)) { discoveryRow($0) }
        } else {
            ForEach(groups, id: \.title) { group in
                Text(group.title)
                    .fleetFont(.caption, weight: .semibold, design: .monospaced)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .padding(.top, 6)
                    .fleetOverviewID("addMiner.discoveryGroup.\(group.title)")
                ForEach(group.candidates) { discoveryRow($0) }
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
                        .fleetOverviewInk(FleetTheme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text([candidate.model, candidate.detectedFamily, candidate.address]
                        .compactMap { $0 }.joined(separator: " · "))
                        .fleetFont(.caption, design: .monospaced)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                #if !HASHFLEET_DESKTOP_ADAPTER
                .frame(maxWidth: .infinity, alignment: .leading)
                #endif

                #if HASHFLEET_DESKTOP_ADAPTER
                FleetOverviewGlyph(kind: isAdded ? .check : .add, tint: isAdded ? FleetTheme.positive : FleetTheme.accent)
                #else
                Image(systemName: isAdded ? "checkmark" : "plus")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(isAdded ? FleetTheme.positive : FleetTheme.accent)
                    .frame(width: 34, height: 34)
                    .background((isAdded ? FleetTheme.positive : FleetTheme.accent).opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                #endif
            }
            .fleetCard(padding: 10, border: FleetTheme.separator, cornerRadius: 12)
            #if !HASHFLEET_DESKTOP_ADAPTER
            .contentShape(Rectangle())
            #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .desktopSidebarControl(candidate.name, id: "addMiner.discoveryResult.\(candidate.address)",
                               help: "Adds this miner without changing its settings. The list stays open.",
                               status: isAdded ? "Added" : "Not added")
        #else
        .accessibilityIdentifier("addMiner.discoveryResult.\(candidate.address)")
        .accessibilityValue(isAdded ? "Added" : "Not added")
        .accessibilityHint(
            isAdded
                ? "Already in your fleet."
                : "Adds this miner without changing its settings. The list stays open."
        )
        #endif
        .buttonStyle(.plain)
        .disabled(isAdded || !discoveryAllowed)
    }

    private func discoveryActions<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let content = content()
        return DesktopOverviewAxis(stacked: discoveryTextScale >= FleetTypography.expandedTextScale) { content }
        #else
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout { content() }
        #endif
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private func desktopDiscoveryAction(_ title: String, id: String, action: @escaping @MainActor @Sendable () -> Void) -> some View {
        Button(title, action: action).desktopSidebarControl(title, id: id).frame(minHeight: 44)
    }
    #endif

    private func discoveryStatus(title: String, message: String, symbol: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetOverviewGlyph(kind: symbol == "checkmark.circle.fill" ? .check : .warning, tint: tint, size: 22)
            #else
            Image(systemName: symbol)
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            #endif
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .fleetFont(.headline)
                    .fleetOverviewInk(FleetTheme.ink)
                    .fleetOverviewID("addMiner.discoveryOutcome", heading: true)
                Text(message)
                    .fleetFont(.footnote)
                    .fleetOverviewInk(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fleetCard(padding: 11, border: tint.opacity(0.27), cornerRadius: 14)
    }

    func discoveryEmptyState(title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            discoveryStatus(title: title, message: message, symbol: "wifi.exclamationmark", tint: FleetTheme.warning)
            discoveryActions {
                #if HASHFLEET_DESKTOP_ADAPTER
                desktopDiscoveryAction("Try again", id: "addMiner.discoveryRetry", action: startDiscovery)
                    .disabled(!discoveryAllowed)
                #else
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
                #endif
            }
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .contain)
        #endif
        .fleetOverviewID("addMiner.discoveryEmpty")
    }
}
