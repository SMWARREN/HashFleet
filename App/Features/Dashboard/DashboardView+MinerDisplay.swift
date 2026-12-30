#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

/// Discoverable native controls next to the miner list, using the existing saved preferences.
extension DashboardView {
    #if !HASHFLEET_DESKTOP_ADAPTER
    var dashboardViewModeMenu: some View {
        Menu {
            ForEach(FleetPreferences.DashboardMode.allCases) { mode in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        store.preferences.dashboardMode = mode
                    }
                } label: {
                    Label(mode.title, systemImage: store.preferences.dashboardMode == mode ? "checkmark" : "circle")
                }
                .accessibilityIdentifier("dashboard.viewMode.\(mode.rawValue)")
            }
        } label: {
            Label("View", systemImage: "rectangle.3.group")
        }
        .accessibilityValue(store.preferences.dashboardMode.title)
        .accessibilityIdentifier("dashboard.viewMode")
    }
    #endif

    var minerDisplayButton: some View {
        @Bindable var preferences = store.preferences
        let compactCards = usesNumberFirstOverview || store.preferences.dashboardMode == .essentials
            ? $numberFirstCompactCards : $preferences.compactCards
        return DashboardMinerDisplayControl(preferences: preferences, compactCards: compactCards)
    }
}

private struct DashboardMinerDisplayControl: View {
    let preferences: FleetPreferences
    @Binding var compactCards: Bool
    @State private var showingOptions = false

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Button { showingOptions = true } label: {
            HStack(spacing: 8) {
                FleetOverviewGlyph(kind: .sort)
                Text("Sort").fleetFont(.footnote, weight: .semibold)
            }.frame(minWidth: 48, minHeight: 44)
        }
        .desktopSidebarControl("Sort and display miners", id: "dashboard.minerDisplay")
        .buttonStyle(.plain)
        .sheet(isPresented: $showingOptions) {
            DashboardMinerDisplaySheet(preferences: preferences, compactCards: $compactCards)
        }
        #else
        Button {
            showingOptions = true
        } label: {
            Label("Sort", systemImage: "arrow.up.arrow.down")
                .fleetFont(.footnote, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
                .frame(minWidth: 48, minHeight: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingOptions) {
            DashboardMinerDisplaySheet(preferences: preferences, compactCards: $compactCards)
        }
        .accessibilityLabel("Sort and display miners")
        .accessibilityIdentifier("dashboard.minerDisplay")
        #endif
    }
}

private struct DashboardMinerDisplaySheet: View {
    @Bindable var preferences: FleetPreferences
    @Binding var compactCards: Bool
    @Environment(\.dismiss) private var dismiss
    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.dynamicTypeSize) private var textSize
    #endif

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Sort and display miners").fleetOverviewID("minerDisplay.title", heading: true)
                    .fleetFont(.title2, weight: .bold)
                Menu("Sort by: \(preferences.sort.title)") {
                    ForEach(FleetPreferences.SortOption.allCases) { option in
                        Button(option.title + (preferences.sort == option ? " (selected)" : "")) {
                            preferences.sort = option
                        }
                    }
                }
                Menu(preferences.ascending ? "Order: Ascending" : "Order: Descending") {
                    Button("Ascending") { preferences.ascending = true }
                    Button("Descending") { preferences.ascending = false }
                }
                Toggle("Compact cards", isOn: $compactCards)
                Text("Start miner cards collapsed.").fleetFont(.caption).foregroundColor(FleetTheme.secondary)
                Button("Done") { dismiss() }.desktopSidebarControl("Done", id: "minerDisplay.done")
            }.fleetPageContainer()
        }.frame(idealWidth: 460, idealHeight: 320).presentationBackground(FleetTheme.canvas)
        #else
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                header
                FleetMinerDetailGrid(maximumColumns: FleetLayout.isMac && !textSize.isAccessibilitySize ? 2 : 1,
                                     minimumColumnWidth: 270, spacing: 12) {
                    sortPanel
                    displayPanel
                }
                Button("Done") { dismiss() }
                    .buttonStyle(FleetPrimaryButtonStyle(size: .compact, fullWidth: !FleetLayout.isMac))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("minerDisplay.done")
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .fleetPageContainer(compactMaxWidth: FleetLayout.readableWidth)
        }
        .foregroundStyle(FleetTheme.ink)
        .background(FleetTheme.canvas)
        .presentationBackground(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .fleetMinerDialog(width: 680, height: 428, startsCompactOnPhone: true, compactPhoneHeight: 625)
        #if os(iOS)
        .presentationDragIndicator(.visible)
        #endif
        .accessibilityIdentifier("minerDisplay.sheet")
        #endif
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private var header: some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        return HStack(spacing: 12) {
            if !textSize.isAccessibilitySize {
                Image(systemName: "arrow.up.arrow.down")
                    .fleetFont(.title3, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityHidden(true)
            }
            Text("Sort and display miners")
                .fleetFont(.title2, weight: .bold)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("minerDisplay.title")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(15)
        .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
        .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
    }

    private var sortPanel: some View {
        panel {
            Text("Sort by")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 122, spacing: 8) {
                ForEach(FleetPreferences.SortOption.allCases) { option in
                    choice(option.title, selected: preferences.sort == option, identifier: "minerDisplay.sort.\(option.id)") {
                        preferences.sort = option
                    }
                }
            }
        }
    }

    private var displayPanel: some View {
        panel {
            Text("Order")
                .fleetFont(.headline)
                .accessibilityAddTraits(.isHeader)
            FleetMinerDetailGrid(maximumColumns: textSize.isAccessibilitySize ? 1 : 2,
                                 minimumColumnWidth: 122, spacing: 8) {
                choice("Ascending", selected: preferences.ascending, identifier: "minerDisplay.ascending") {
                    preferences.ascending = true
                }
                choice("Descending", selected: !preferences.ascending, identifier: "minerDisplay.descending") {
                    preferences.ascending = false
                }
            }

            Divider().overlay(FleetTheme.separator)

            Toggle(isOn: $compactCards) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Compact cards")
                        .fleetFont(.subheadline, weight: .semibold)
                    Text("Start miner cards collapsed.")
                        .fleetFont(.caption)
                        .foregroundStyle(FleetTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .toggleStyle(.switch)
            .frame(minHeight: 44)
            .accessibilityLabel("Compact cards")
            .accessibilityIdentifier("minerDisplay.compact")
        }
    }

    private func panel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10, content: content)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .fleetCard(padding: 13, border: FleetTheme.separator, cornerRadius: 16)
    }

    private func choice(_ title: String, selected: Bool, identifier: String, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10)
        return Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? FleetTheme.accent : FleetTheme.secondary)
                    .accessibilityHidden(true)
                Text(title)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .fleetFont(.subheadline, weight: selected ? .semibold : .medium)
            .foregroundStyle(FleetTheme.ink)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .frame(minHeight: 44)
            .background(selected ? FleetTheme.accent.opacity(0.10) : FleetTheme.canvas, in: shape)
            .overlay { shape.strokeBorder(selected ? FleetTheme.accent : FleetTheme.separator).allowsHitTesting(false) }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
    #endif
}

extension DashboardView {
    // Dashboard footer and list summaries.
    var footer: some View {
        HStack(alignment: .top, spacing: 8) {
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetOverviewGlyph(kind: .network, tint: FleetTheme.secondary)
            Text(store.isDemo ? "Demo data stays separate from your real fleet."
                 : "Direct to your miners. Private by design. Use Refresh fleet to update your readings.")
            #else
            Image(systemName: "network")
            Text(
                store.isDemo
                    ? "Demo data stays separate from your real fleet."
                    : (FleetLayout.isMac
                        ? "Direct to your miners. Private by design.\nPress ⌘R to refresh your fleet."
                        : "Direct to your miners. Private by design.\nPull down to refresh your fleet.")
            )
            #endif
        }
        .fleetFont(.footnote)
        .fleetOverviewInk(FleetTheme.secondary)
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.top, 2)
    }

    var filteredDevices: [MinerDevice] {
        let devices = store.preferences.sorted(store.visibleDevices, snapshots: store.snapshots)
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return devices }
        return devices.filter { device in
            device.name.localizedCaseInsensitiveContains(query)
                || device.address.localizedCaseInsensitiveContains(query)
                || store.snapshots[device.id]?.info?.asicModel.localizedCaseInsensitiveContains(query) == true
        }
    }

    var attentionSummary: FleetAttentionSummary {
        FleetAttentionSummary(
            devices: store.visibleDevices,
            snapshots: store.snapshots,
            liveConnectionErrors: store.liveConnectionErrors
        )
    }

    var dashboardListSummary: FleetDashboardListSummary {
        FleetDashboardListSummary(
            totalCount: store.visibleDevices.count,
            onlineCount: store.onlineCount,
            attentionCount: attentionSummary.count,
            isRefreshing: store.isRefreshing,
            reconnectingCount: store.reconnectingCount
        )
    }
}
