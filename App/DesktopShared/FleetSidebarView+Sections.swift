#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension FleetSidebarView {
    var noMinerMatches: some View {
        HStack(alignment: .top, spacing: 10) {
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopSidebarGlyph(kind: .search).icon(FleetTheme.accent)
                .frame(width: 30, height: 30)
                .background { RoundedRectangle(cornerRadius: 8).fill(FleetTheme.accent.opacity(0.10)) }
            #else
            Image(systemName: "magnifyingglass")
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 30, height: 30)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            #endif
            VStack(alignment: .leading, spacing: 4) {
                Text("No matching miners")
                    .fleetFont(.subheadline, weight: .semibold)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .foregroundColor(FleetTheme.ink)
                    .desktopSidebarText(id: "sidebar.minerSearchEmpty")
                    #else
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityIdentifier("sidebar.minerSearchEmpty")
                    #endif
                Text("Try a different name or address.")
                    .fleetFont(.footnote)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .foregroundColor(FleetTheme.secondary)
                    #else
                    .foregroundStyle(FleetTheme.secondary)
                    #endif
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 12)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .listRowBackground(Color.clear)
        #endif
    }

    var emptyMinerRow: some View {
        Button {
            showingAddMiner = true
        } label: {
            #if HASHFLEET_DESKTOP_ADAPTER
            HStack(spacing: 8) {
                DesktopSidebarGlyph(kind: .addCircle).icon(FleetTheme.accent)
                Text("Add your first miner").foregroundColor(FleetTheme.accent)
            }
            .fleetFont(.subheadline)
            .frame(minHeight: 44)
            #else
            let label = Label("Add your first miner", systemImage: "plus.circle")
                .fleetFont(.subheadline)
            if showsAsMenu {
                label.modifier(FleetMenuRowSurface(featured: false))
            } else {
                label
            }
            #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .desktopSidebarControl("Add your first miner", id: "sidebar.addFirstMiner")
        .buttonStyle(.plain)
        #else
        .modifier(FleetMenuRowInsets(enabled: showsAsMenu))
        #endif
    }

    func revealSidebarDestination(_ destination: FleetSidebarDestination?) {
        guard isEssentials, let destination,
              FleetSidebarNavigation.analytics.contains(destination)
                || FleetSidebarNavigation.additional.contains(destination) else { return }
        showsMoreTools = true
    }

    var moreToolsDisclosure: some View {
        Button {
            showsMoreTools.toggle()
        } label: {
            let row = HStack(spacing: 8) {
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopSidebarGlyph(kind: .more).icon(FleetTheme.ink)
                Text("More tools").foregroundColor(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                #else
                Label("More tools", systemImage: "ellipsis.circle")
                    .fixedSize(horizontal: false, vertical: true)
                #endif
                Spacer(minLength: 0)
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopSidebarGlyph(kind: showsMoreTools ? .up : .down).icon(FleetTheme.secondary)
                #else
                Image(systemName: showsMoreTools ? "chevron.up" : "chevron.down")
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
                #endif
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .foregroundColor(FleetTheme.ink)
            #else
            .foregroundStyle(FleetTheme.ink)
            #endif
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopMeasuredControlLabel { row }
            #else
            let target = row.contentShape(Rectangle())
            if showsAsMenu {
                target.modifier(FleetMenuRowSurface(featured: false))
            } else {
                target
            }
            #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .desktopSidebarControl("More tools", id: "sidebar.moreTools", status: showsMoreTools ? "Expanded" : "Collapsed")
        .buttonStyle(.plain)
        #else
        .buttonStyle(.plain)
        .modifier(FleetMenuRowInsets(enabled: showsAsMenu))
        .accessibilityValue(showsMoreTools ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("sidebar.moreTools")
        #endif
    }

    func minerSectionHeading(_ title: String) -> some View {
        HStack {
            sidebarSectionHeader(title)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .accessibilityAddTraits(.isHeader)
                #endif
            Spacer()
            Button {
                showingAddMiner = true
            } label: {
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopSidebarGlyph(kind: .add).icon(FleetTheme.accent)
                    .frame(width: 44, height: 44)
                #else
                if showsAsMenu {
                    Label("Add miner", systemImage: "plus")
                        .labelStyle(.titleAndIcon)
                        .fleetFont(.footnote, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                } else {
                    Label("Add a new miner", systemImage: "plus")
                        .labelStyle(.iconOnly)
                        .fleetFont(.caption, weight: .bold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: FleetLayout.sidebarAddTargetSize, height: FleetLayout.sidebarAddTargetSize)
                        .contentShape(Rectangle())
                }
                #endif
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .desktopSidebarControl("Add a new miner", id: "sidebar.addMiner", help: "Add a new miner")
            .buttonStyle(.plain)
            #else
            .buttonStyle(.plain)
            .accessibilityIdentifier("sidebar.addMiner")
            .help("Add a new miner")
            #endif
            if !store.isDemo, !store.devices.isEmpty {
                #if HASHFLEET_DESKTOP_ADAPTER
                if let onReviewDeleteAll {
                    DesktopSidebarMinerActions(add: { showingAddMiner = true }, reviewDelete: onReviewDeleteAll)
                }
                #else
                Menu {
                    Button("Add miner…", systemImage: "plus") { showingAddMiner = true }
                    Divider()
                    Button("Delete all miners…", systemImage: "trash", role: .destructive) {
                        confirmingDeleteAll = true
                    }
                    .accessibilityIdentifier("sidebar.deleteAllMiners")
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .fleetFont(.caption, weight: .bold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: FleetLayout.sidebarAddTargetSize, height: FleetLayout.sidebarAddTargetSize)
                        .contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Miner actions")
                .accessibilityIdentifier("sidebar.minerActions")
                .help("Miner actions")
                #endif
            }
        }
    }
}
