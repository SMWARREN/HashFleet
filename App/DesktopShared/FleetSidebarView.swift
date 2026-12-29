#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

/// The dedicated macOS and wide iPad sidebar view giving direct access to all fleet features.
struct FleetSidebarView: View {
    @Binding var selection: FleetSidebarDestination?
    @Bindable var store: FleetStore
    #if !HASHFLEET_DESKTOP_ADAPTER
    var insights: MiningInsightsStore
    #endif
    @Binding var showingAddMiner: Bool
    #if HASHFLEET_DESKTOP_ADAPTER
    var onRefresh: @MainActor @Sendable () -> Void
    var onSelect: (@MainActor @Sendable (FleetSidebarDestination) -> Void)?
    var workspaceFocus: DesktopSidebarFocus? = nil
    var searchRequest: UUID? = nil
    var onReviewDeleteAll: (@MainActor @Sendable () -> Void)? = nil
    @Environment(\.desktopExternalActionsEnabled) private var externalActionsEnabled
    #else
    var onRefresh: () -> Void
    var onSelect: ((FleetSidebarDestination) -> Void)?
    #endif
    var showsAsMenu = false

    @State private var searchText = ""
    #if !HASHFLEET_DESKTOP_ADAPTER
    @State private var confirmingDeleteAll = false
    #endif
    @State private var showsMoreTools = false
    #if HASHFLEET_DESKTOP_ADAPTER
    @State private var nativeFocusState = DesktopSidebarFocus.StateValue()
    private var nativeFocus: DesktopSidebarFocus { workspaceFocus ?? nativeFocusState.focus }
    #else
    @FocusState private var minerSearchFocused: Bool
    #endif
    #if HASHFLEET_DESKTOP_ADAPTER || os(macOS)
    @State private var showsSidebarSearch = false
    #endif
    #if !HASHFLEET_DESKTOP_ADAPTER && os(macOS)
    @FocusState private var focusedDestination: FleetSidebarDestination?
    #endif

    private var searchQuery: String { FleetSidebarNavigation.query(from: searchText) }

    private var filteredDevices: [MinerDevice] {
        FleetSidebarNavigation.filteredDevices(store.visibleDevices, matching: searchQuery)
    }

    private var isEssentials: Bool { store.preferences.dashboardMode == .essentials }

    var body: some View {
        let results = filteredDevices
        FleetSidebarShell {
            #if HASHFLEET_DESKTOP_ADAPTER
            if workspaceFocus == nil && !showsSidebarSearch { findMinerControl }
            #endif
            #if HASHFLEET_DESKTOP_ADAPTER || os(macOS)
            if showsSidebarSearch {
                HStack(alignment: .top, spacing: 4) {
                    minerSearch(identifier: "sidebar.search", count: results.count)
                    Button("Done") { closeSidebarSearch() }
                        #if HASHFLEET_DESKTOP_ADAPTER
                        .desktopSidebarControl("Done", id: "sidebar.search.done", help: "Close miner search (Esc)")
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundColor(FleetTheme.accent)
                        .frame(minWidth: 44, minHeight: 46)
                        .buttonStyle(.plain)
                        #else
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(minWidth: 44, minHeight: 46)
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)
                        .help("Close miner search (Esc)")
                        .accessibilityIdentifier("sidebar.search.done")
                        #endif
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .onExitCommand { closeSidebarSearch() }
                #endif
            }
            #endif
            FleetSidebarList(selection: $selection, showsAsMenu: showsAsMenu) {
                FleetSidebarSections(
                    visibleMinerCount: store.visibleDevices.count, results: results,
                    isEssentials: isEssentials, showsMoreTools: showsMoreTools, showsAsMenu: showsAsMenu
                ) { title in
                    sidebarSectionHeader(title)
                } overview: {
                    overviewRow
                } minerHeading: { title in
                    minerSectionHeading(title)
                    #if os(iOS)
                        .modifier(FleetMenuRowInsets(enabled: showsAsMenu))
                    #endif
                } search: {
                    minerSearch(identifier: "fleetMenu.search", count: results.count)
                        #if !HASHFLEET_DESKTOP_ADAPTER
                        .modifier(FleetMenuRowInsets(enabled: true))
                        #endif
                } minerRow: { device in
                    sidebarDestinationRow(.miner(device.id), device: device) {
                        MinerSidebarRow(
                            device: device,
                            snapshot: store.snapshots[device.id],
                            isDemo: store.isDemo,
                            isLive: store.liveConnectedDeviceIDs.contains(device.id),
                            wrapsName: showsAsMenu
                        )
                    }
                } empty: {
                    emptyMinerRow
                } noMatches: {
                    noMinerMatches
                        #if !HASHFLEET_DESKTOP_ADAPTER
                        .modifier(FleetMenuRowInsets(enabled: showsAsMenu))
                        #endif
                } fixedRow: { destination in
                    if let title = destination.fixedTitle {
                        sidebarDestinationRow(destination) { FleetSidebarTileLabel(title: title, destination: destination) }
                    }
                } moreTools: {
                    moreToolsDisclosure
                }
            }
            #if !HASHFLEET_DESKTOP_ADAPTER
            .scrollContentBackground(.hidden)
            .background(showsAsMenu ? FleetTheme.canvas : FleetTheme.sidebarSurface)
            .labelStyle(FleetSidebarLabelStyle())
            #endif
            .fleetFont(.body)
            #if !HASHFLEET_DESKTOP_ADAPTER
            #if os(macOS)
            .environment(\.defaultMinListRowHeight, 44)
            #else
            .environment(\.defaultMinListRowHeight, showsAsMenu ? 44 : 32)
            #endif
            .modifier(FleetSidebarSearchModifier(text: $searchText, showsAsMenu: showsAsMenu))
            #if os(macOS)
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button("Find a miner", systemImage: "magnifyingglass") { openSidebarSearch() }
                    .labelStyle(.iconOnly)
                    .fleetToolbarButton()
                    .keyboardShortcut("f", modifiers: .command)
                    .help("Find a miner (⌘F)")
                    .accessibilityIdentifier("sidebar.findMiner")
                }
                .fleetUnadornedToolbarBackground()
            }
            #endif
            #endif

        } footer: {
            FleetSidebarFooter(
                onlineCount: store.onlineCount,
                visibleMinerCount: store.visibleDevices.count,
                isDemo: store.isDemo,
                totalHashrate: store.totalHashrate,
                onRefresh: onRefresh,
                showsAsMenu: showsAsMenu
            )
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .background {
            RoundedRectangle(cornerRadius: showsAsMenu ? 0 : 24)
                .fill(showsAsMenu ? FleetTheme.canvas : FleetTheme.sidebarSurface)
        }
        .padding(.top, showsAsMenu ? 0 : 8)
        #elseif os(macOS)
        .fleetMacSidebarSurface(fill: FleetTheme.sidebarSurface)
        #else
        .background(showsAsMenu ? FleetTheme.canvas : FleetTheme.sidebarSurface)
        #endif
        #if !HASHFLEET_DESKTOP_ADAPTER
        .fleetWindowToolbarChrome()
        #endif
        .onChange(of: selection, initial: true) {
            revealSidebarDestination(selection)
        }
        .onChange(of: isEssentials) {
            if isEssentials { revealSidebarDestination(selection) }
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .onChange(of: searchRequest, initial: true) {
            if searchRequest != nil { openSidebarSearch() }
        }
        #else
        .sheet(isPresented: $confirmingDeleteAll) {
            FleetDeleteAllConfirmation(store: store) { selection = .overview }
        }
        .fleetDismissPresentationsOnNavigation { confirmingDeleteAll = false }
        #endif
    }

    private var overviewRow: some View {
        sidebarDestinationRow(.overview) {
            #if HASHFLEET_DESKTOP_ADAPTER
            overviewReadings
            #else
            if showsAsMenu {
                HStack(spacing: 12) {
                    Image(systemName: "gauge.with.needle")
                        .fleetFont(.title3, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 42, height: 42)
                        .background(FleetTheme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Overview").fleetFont(.headline)
                        Text("Fleet hashrate and miner status")
                            .fleetFont(.footnote)
                            .foregroundStyle(FleetTheme.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                overviewReadings
            }
            #endif
        }
    }

    private var overviewReadings: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let title = FleetSidebarTileLabel(title: "Overview", destination: .overview)
        let badge = DesktopReadingText(text: FleetFormat.hashrateWithUnit(store.totalHashrate),
                                       oneLine: true, identifier: "sidebar.overviewRate")
            .font(FleetTheme.mono(10))
            .foregroundColor(FleetTheme.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background { Capsule().fill(FleetTheme.surface) }
            .fixedSize(horizontal: true, vertical: false)
        return FleetHorizontalFit {
            HStack(spacing: 4) {
                title.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                if store.totalHashrate > 0 { badge }
            }
        } fallback: {
            VStack(alignment: .leading, spacing: 4) {
                title
                if store.totalHashrate > 0 { badge }
            }
        }
        #else
        HStack {
            FleetSidebarTileLabel(title: "Overview", destination: .overview)
            Spacer()
            if store.totalHashrate > 0 {
                Text(FleetFormat.hashrateWithUnit(store.totalHashrate))
                    .font(FleetTheme.mono(10))
                    .fleetPillPadding()
                    .background(FleetTheme.surface, in: Capsule())
            }
        }
        #endif
    }

    private func minerSearch(identifier: String, count: Int) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        FleetSidebarMinerSearch(text: $searchText, focus: nativeFocus, close: { closeSidebarSearch() },
                               resultCount: searchQuery.isEmpty ? nil : count, identifier: identifier)
        #else
        FleetSidebarMinerSearch(text: $searchText, isFocused: $minerSearchFocused,
                               resultCount: searchQuery.isEmpty ? nil : count, identifier: identifier)
        #endif
    }

    private var noMinerMatches: some View {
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

    private var emptyMinerRow: some View {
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

    private func revealSidebarDestination(_ destination: FleetSidebarDestination?) {
        guard isEssentials, let destination,
              FleetSidebarNavigation.analytics.contains(destination)
                || FleetSidebarNavigation.additional.contains(destination) else { return }
        showsMoreTools = true
    }

    private var moreToolsDisclosure: some View {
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

    private func minerSectionHeading(_ title: String) -> some View {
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

    @ViewBuilder
    private func sidebarDestinationRow<Label: View>(
        _ destination: FleetSidebarDestination,
        device: MinerDevice? = nil,
        @ViewBuilder label: @escaping @MainActor @Sendable () -> Label
    ) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER || os(macOS)
        let button = Button {
            activate(destination)
        } label: {
            let row = label()
                // Keep both text and trailing readings away from the rounded selection edge.
                .padding(FleetSurfaceSpacing.selection)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .contentShape(Rectangle())
                #endif
                .background {
                    if selection == destination {
                        #if HASHFLEET_DESKTOP_ADAPTER
                        RoundedRectangle(cornerRadius: 10).fill(FleetTheme.sidebarSelection)
                        #else
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(FleetTheme.sidebarSelection)
                        #endif
                    }
                }
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopMeasuredControlLabel { row }
            #else
            row
            #endif
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        button.desktopSidebarControl(
            device?.name ?? destination.fixedTitle ?? "Overview", id: "sidebar.destination.\(destination.id)",
            status: selection == destination ? "Selected" : "", focus: nativeFocus,
            target: .destination(destination), onMove: desktopFocusMovement(from: destination),
            minerCommands: externalActionsEnabled ? device.map(FleetMinerRowCommands.init(device:)) : nil
        )
        .buttonStyle(.plain)
        #else
        button
        .buttonStyle(.plain)
        .selectionDisabled()
        .listRowBackground(Color.clear)
        .accessibilityAddTraits(selection == destination ? .isSelected : [])
        .focused($focusedDestination, equals: destination)
        .onMoveCommand { direction in moveSidebarFocus(direction, from: destination) }
        .accessibilityIdentifier("sidebar.destination.\(destination.id)")
        #endif
        #else
        // Explicit activation includes the already-selected row, so touch, keyboard
        // and VoiceOver use the same root-resetting selection binding.
        Button {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
                NSLog("[FleetSidebarActivation] button %@", destination.id)
            }
            #endif
            activate(destination)
        } label: {
            if showsAsMenu {
                HStack(spacing: 10) {
                    label()
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right")
                        .fleetFont(.caption2, weight: .semibold)
                        .foregroundStyle(FleetTheme.secondary)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(FleetTheme.ink)
                .modifier(FleetMenuRowSurface(featured: destination == .overview))
            } else {
                label()
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .modifier(FleetMenuRowInsets(enabled: showsAsMenu))
        .tag(destination)
        .accessibilityAddTraits(selection == destination ? .isSelected : [])
        .accessibilityIdentifier("sidebar.destination.\(destination.id)")
        #endif
    }

    private func sidebarSectionHeader(_ title: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Text(title)
            .desktopSidebarText(isHeading: true)
            .fleetFont(.caption, weight: .semibold)
            .foregroundColor(FleetTheme.ink)
        #else
        Group {
            if showsAsMenu {
                Text(title)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .textCase(nil)
            } else {
                Text(title)
            #if os(macOS)
                    .fleetFont(.body)
            #endif
            }
        }
        #endif
    }

    private func activate(_ destination: FleetSidebarDestination) {
        if let onSelect {
            onSelect(destination)
        } else {
            selection = destination
        }
    }

    #if HASHFLEET_DESKTOP_ADAPTER
    private var findMinerControl: some View {
        Button { openSidebarSearch() } label: {
            DesktopSidebarGlyph(kind: .search).icon(FleetTheme.accent)
                .frame(width: 44, height: 44)
        }
        .desktopSidebarControl("Find a miner", id: "sidebar.findMiner", help: "Find a miner (Ctrl+F)",
                               focus: nativeFocus, target: .find)
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, 12)
    }

    private func desktopFocusMovement(from destination: FleetSidebarDestination)
        -> @MainActor @Sendable (Bool) -> Void {
        { [weak nativeFocus, store, query = $searchText, disclosure = $showsMoreTools, selection = $selection, onSelect] down in
            let results = FleetSidebarNavigation.filteredDevices(store.visibleDevices,
                matching: FleetSidebarNavigation.query(from: query.wrappedValue))
            let order = Self.sidebarFocusOrder(filteredDevices: results.map(\.id),
                analytics: FleetSidebarNavigation.analytics,
                isEssentials: store.preferences.dashboardMode == .essentials,
                showsMoreTools: disclosure.wrappedValue)
            guard let next = FleetSidebarNavigation.adjacentDestination(in: order, from: destination, movingDown: down) else { return }
            nativeFocus?.request(.destination(next))
            if let onSelect { onSelect(next) } else { selection.wrappedValue = next }
        }
    }
    #elseif os(macOS)
    private func moveSidebarFocus(_ direction: MoveCommandDirection, from destination: FleetSidebarDestination) {
        let destinations = Self.sidebarFocusOrder(
            filteredDevices: filteredDevices.map(\.id),
            analytics: FleetSidebarNavigation.analytics,
            isEssentials: isEssentials,
            showsMoreTools: showsMoreTools
        )
        guard direction == .up || direction == .down,
              let next = FleetSidebarNavigation.adjacentDestination(
                in: destinations, from: destination, movingDown: direction == .down
              ) else { return }
        focusedDestination = next
        activate(next)
    }
    #endif

    #if HASHFLEET_DESKTOP_ADAPTER || os(macOS)
    private func openSidebarSearch() {
        showsSidebarSearch = true
        #if HASHFLEET_DESKTOP_ADAPTER
        nativeFocus.request(.search)
        #else
        minerSearchFocused = true
        #endif
    }

    private func closeSidebarSearch() {
        searchText = ""
        showsSidebarSearch = false
        #if HASHFLEET_DESKTOP_ADAPTER
        nativeFocus.request(.find)
        #else
        minerSearchFocused = false
        #endif
    }
    #endif
}

#if HASHFLEET_DESKTOP_ADAPTER || os(macOS)
extension FleetSidebarView {
    static func sidebarFocusOrder(
        filteredDevices: [UUID],
        analytics: [FleetSidebarDestination],
        isEssentials: Bool,
        showsMoreTools: Bool
    ) -> [FleetSidebarDestination] {
        FleetSidebarNavigation.focusOrder(
            filteredDevices: filteredDevices,
            analytics: analytics,
            isEssentials: isEssentials,
            showsMoreTools: showsMoreTools
        )
    }
}
#endif
