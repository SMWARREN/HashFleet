#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

#if !HASHFLEET_DESKTOP_ADAPTER
struct MinerPoolChangeReview: View {
    let device: MinerDevice
    let change: MinerEssentialsPoolChange
    let canSave: Bool
    let isSaving: Bool
    let failure: String?
    let onCancel: () -> Void
    let onSave: () -> Void
    @Environment(\.dynamicTypeSize) var textSize

    var usesColumns: Bool { FleetLayout.isMac && !textSize.isAccessibilitySize }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    targetCard
                    FleetMinerDetailGrid(maximumColumns: usesColumns ? 2 : 1, minimumColumnWidth: 250, spacing: 12) {
                        connectionCard(change.baseline.connection, requested: false)
                        connectionCard(change.requested, requested: true)
                    }
                    consequences
                }
                .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { actions }
            .background(FleetTheme.canvas)
            .foregroundStyle(FleetTheme.ink)
            .tint(FleetTheme.accent)
            .navigationTitle("Review pool changes")
            .navigationBarTitleDisplayMode(.inline)
            #if os(iOS)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { cancelButton }
            }
            #endif
            .fleetPerformanceScreen("Review pool changes")
        }
        .fleetMinerDialog(width: 700, height: 610)
        .interactiveDismissDisabled(isSaving)
    }

    private var targetCard: some View {
        let role = change.baseline.role
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let tint = role == .primary ? FleetTheme.accent : FleetTheme.chartThird
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(role.title)
                    .fleetFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("settings.pool.reviewRole")
                Text(device.name)
                    .fleetFont(.subheadline, weight: .semibold)
                    .accessibilityIdentifier("settings.pool.reviewTarget")
                Text(device.address)
                    .fleetFont(.caption, design: .monospaced)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !textSize.isAccessibilitySize {
                Image(systemName: role == .primary ? "network" : "arrow.triangle.branch")
                    .fleetFont(.title2, weight: .semibold)
                    .foregroundStyle(tint)
                    .frame(width: 48, height: 48)
                    .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
            }
        }
        .padding(15)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private func connectionCard(_ connection: MinerPoolConnection, requested: Bool) -> some View {
        MinerControlsCard(fillsHeight: usesColumns) {
            Label(requested ? "Requested connection" : "Current connection",
                  systemImage: requested ? "arrow.right.circle" : "link")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            connectionValue("Server and port", value: connection.address,
                            highlighted: requested && connection.address != change.baseline.connection.address)
                .accessibilityIdentifier(requested ? "settings.pool.requestedAddress" : "settings.pool.currentAddress")
            connectionValue("Worker or wallet", value: connection.worker.isEmpty ? "Not configured" : connection.worker,
                            highlighted: requested && connection.worker != change.baseline.connection.worker)
        }
        .accessibilityElement(children: .contain)
    }

    private func connectionValue(_ title: String, value: String, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .fleetFont(.footnote, weight: .medium)
                .foregroundStyle(FleetTheme.secondary)
            Text(verbatim: value)
                .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
                .foregroundStyle(highlighted ? FleetTheme.accent : FleetTheme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private var consequences: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(change.changesPassword ? "Replace saved password" : "Keep saved password", systemImage: "lock")
                .fleetFont(.footnote, weight: .semibold)
                .foregroundStyle(change.changesPassword ? FleetTheme.accent : FleetTheme.secondary)
                .accessibilityIdentifier("settings.pool.passwordChange")
            Label("The miner may reconnect after saving.", systemImage: "arrow.clockwise")
                .fleetFont(.footnote)
                .foregroundStyle(FleetTheme.secondary)
            if let failure {
                Label(failure, systemImage: "exclamationmark.triangle")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
                    .accessibilityIdentifier("settings.pool.reviewError")
            } else if !canSave && !isSaving {
                Label("Reconnect and refresh the miner before saving.", systemImage: "wifi.slash")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.warning)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    var actions: some View {
        HStack {
            #if os(macOS)
            cancelButton
                .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact))
                .keyboardShortcut(.cancelAction)
            Spacer(minLength: 12)
            #endif
            Button(action: onSave) {
                FleetPendingButtonLabel(title: "Save pool", pendingTitle: "Saving…", isPending: isSaving)
            }
            .buttonStyle(FleetPrimaryButtonStyle(size: FleetLayout.isMac ? .compact : .comfortable))
            .disabled(!canSave || isSaving)
            .accessibilityIdentifier("settings.pool.confirm")
        }
        .fleetReadableWidth()
        .padding(.horizontal, FleetLayout.pagePadding)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(FleetTheme.canvas)
        .overlay(alignment: .top) { Divider() }
    }

    private var cancelButton: some View {
        Button("Cancel", role: .cancel, action: onCancel)
            .disabled(isSaving)
            .accessibilityIdentifier("settings.pool.cancelReview")
    }
}
#endif
