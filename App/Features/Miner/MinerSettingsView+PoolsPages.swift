import SwiftUI
import HashFleetCore

extension MinerSettingsView {
    var poolsPage: some View {
        settingsEditorPage("Pools", showsSaveFeedback: false) {
            MinerPoolsMasthead(
                minerName: device.name,
                isDemo: store.isDemo,
                showsReviewNote: !store.isDemo && !offlineReadOnly
            )
            MinerPoolsFallbackNotice(info: info)
            poolRoleOverview
            if let error { Text(error).fleetFont(.footnote).foregroundStyle(FleetTheme.warning) }
        } content: {
            poolSettingsCards
        }
    }

    private var poolRoleOverview: some View {
        let resolved = info.map { ConfiguredMiningPool.resolve(info: $0) } ?? []
        return FleetMinerDetailGrid(
            maximumColumns: FleetLayout.isMac && !dynamicTypeSize.isAccessibilitySize ? 2 : 1,
            minimumColumnWidth: 300
        ) {
            ForEach(MinerPoolRole.allCases) { role in
                MinerPoolRoleCard(
                    reading: MinerPoolRoleReading(role: role, info: info, resolved: resolved),
                    showsChevron: false,
                    showsActivity: store.isDemo || !offlineReadOnly
                )
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("settings.pools.overview.\(role.rawValue)")
            }
        }
    }

    @ViewBuilder
    private var poolSettingsCards: some View {
        if FleetLayout.isMac && !dynamicTypeSize.isAccessibilitySize {
            FleetMinerDetailGrid(minimumColumnWidth: 322, spacing: 12) {
                AnyView(VStack(alignment: .leading, spacing: 12) {
                    soloPoolPresets
                    configuredPoolSlots
                    activePoolSlots
                })
                AnyView(pools)
            }
        } else {
            soloPoolPresets
            configuredPoolSlots
            pools
            activePoolSlots
        }
    }

    /// Which configured slots the miner uses as primary and fallback. Changing a
    /// role is reviewed separately from editing the slot's connection details.
    var activePoolSlots: some View {
        settingsHubCard {
            settingsHubHeader(
                "Active pool slots",
                subtitle: "Choose the primary and fallback roles.",
                symbol: "arrow.triangle.branch"
            )
            Divider().overlay(FleetTheme.separator)
            fieldLabel("Primary slot")
            Picker("Primary slot", selection: $primarySlot) { ForEach(0..<8) { Text(poolSlotTitle($0)).tag($0) } }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            fieldLabel("Fallback slot")
            Picker("Fallback slot", selection: $secondarySlot) { ForEach(0..<8) { Text(poolSlotTitle($0)).tag($0) } }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            fieldNote("primaryPoolIndex", label: "the active pool slots")
            Text(
                ("Configure these slots first. Slot IDs are not array offsets. "
                + "Legacy firmware may not implement pool slots.")
            )
            .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
            proposalReviewButton("Review active slot selection") {
                show(.settings, object: ["primaryPoolIndex": primarySlot, "secondaryPoolIndex": secondarySlot])
            }
            Text("Review and confirm before sending to your miner.")
                .fleetFont(.caption).foregroundStyle(FleetTheme.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    var tuningPage: some View {
        MinerTuningPreviewRoute(device: device, store: store, insights: insights)
    }
}
