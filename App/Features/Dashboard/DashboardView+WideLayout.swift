import SwiftUI
#if os(macOS)
import AppKit
#endif
import HashFleetCore

/// Wide-window arrangement for the dashboard (iPad and the iPad app on a Mac). Phones keep the
/// existing single column because their width never reaches the two-column threshold.
extension DashboardView {
    func fleetMenu(onRefresh: @escaping () -> Void) -> some View {
        FleetPageNavigationStack {
            FleetSidebarView(
                selection: Binding(
                    get: { nil },
                    set: { if let destination = $0 { selectFleetMenuDestination(destination) } }
                ),
                store: store,
                insights: insights,
                showingAddMiner: Binding(
                    get: { false },
                    set: { if $0 { routeToDashboardPage(.addMiner) } }
                ),
                onRefresh: onRefresh,
                showsAsMenu: true
            )
            .navigationTitle("Fleet Menu")
            .navigationBarTitleDisplayMode(.inline)
            .fleetPerformanceScreen("Fleet Menu")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { showingSideMenu = false }
                        .accessibilityIdentifier("fleetMenu.done")
                }
            }
        }
        .fleetPageSheet()
    }

    private func selectFleetMenuDestination(_ destination: FleetSidebarDestination) {
        switch destination {
        case .overview: routeToDashboardPage(.overview)
        case .miner(let id): routeToDashboardPage(.miner(id))
        case .network: routeToDashboardPage(.network)
        case .energy: routeToDashboardPage(.energy)
        case .achievements: routeToDashboardPage(.achievements)
        case .reports: routeToDashboardPage(.reports)
        case .backup: routeToDashboardPage(.backup)
        case .monitoring, .preferences: routeToDashboardPage(.settings)
        case .about: routeToDashboardPage(.about)
        case .support: routeToDashboardPage(.support)
        }
    }

    func isWideDashboard(_ viewport: GeometryProxy) -> Bool {
        FleetLayout.usesTwoColumns(
            width: FleetLayout.dashboardAvailableWidth(for: viewport.size.width),
            regularSizeClass: !usesCompactHorizontalLayout
        ) && !dynamicTypeSize.isAccessibilitySize
    }

    /// Places two related cards side by side on wide windows, stacked otherwise.
    @ViewBuilder
    func dashboardPair<Leading: View, Trailing: View>(
        wide: Bool,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        if wide && FleetLayout.isMac {
            FleetMinerDetailGrid(maximumColumns: 2, minimumColumnWidth: 320, spacing: 14) {
                leading()
                trailing()
            }
        } else if wide {
            HStack(alignment: .top, spacing: 14) {
                leading().frame(maxWidth: .infinity, alignment: .top)
                trailing().frame(maxWidth: .infinity, alignment: .top)
            }
        } else {
            leading()
            trailing()
        }
    }
}

/// Navigation targets accessible directly from the Mac / wide sidebar.
enum FleetSidebarDestination: Hashable, Identifiable, Sendable {
    case overview
    case miner(UUID)
    case network
    case energy
    case achievements
    case reports
    case backup
    case monitoring
    case preferences
    case about
    case support

    var id: String {
        switch self {
        case .overview: return "overview"
        case .miner(let id): return "miner-\(id.uuidString)"
        case .network: return "network"
        case .energy: return "energy"
        case .achievements: return "achievements"
        case .reports: return "reports"
        case .backup: return "backup"
        case .monitoring: return "monitoring"
        case .preferences: return "preferences"
        case .about: return "about"
        case .support: return "support"
        }
    }
}

/// The dedicated macOS and wide iPad sidebar view giving direct access to all fleet features.
struct FleetSidebarView: View {
    @Binding var selection: FleetSidebarDestination?
    @Bindable var store: FleetStore
    var insights: MiningInsightsStore
    @Binding var showingAddMiner: Bool
    var onRefresh: () -> Void
    var onSelect: ((FleetSidebarDestination) -> Void)?
    var showsAsMenu = false

    @State private var searchText = ""
    @State private var confirmingDeleteAll = false
    @State private var showsMoreTools = false
    @FocusState private var minerSearchFocused: Bool
    #if os(macOS)
    @State private var showsSidebarSearch = false
    @FocusState private var focusedDestination: FleetSidebarDestination?
    #endif

    private var searchQuery: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var filteredDevices: [MinerDevice] {
        let query = searchQuery.lowercased()
        guard !query.isEmpty else { return store.visibleDevices }
        return store.visibleDevices.filter { device in
            device.name.lowercased().contains(query) ||
            device.address.lowercased().contains(query)
        }
    }

    private var isEssentials: Bool { store.preferences.dashboardMode == .essentials }

    private var analyticsDestinations: [FleetSidebarDestination] { [.network, .energy, .achievements, .reports] }
    private var additionalDestinations: [FleetSidebarDestination] { [.backup, .about, .support] }

    var body: some View {
        let results = filteredDevices
        VStack(spacing: 0) {
            #if os(macOS)
            if showsSidebarSearch {
                HStack(alignment: .top, spacing: 4) {
                    minerSearch(identifier: "sidebar.search", count: results.count)
                    Button("Done") { closeSidebarSearch() }
                        .fleetFont(.subheadline, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .frame(minWidth: 44, minHeight: 46)
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)
                        .help("Close miner search (Esc)")
                        .accessibilityIdentifier("sidebar.search.done")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .onExitCommand { closeSidebarSearch() }
            }
            #endif
            FleetSidebarList(selection: $selection, showsAsMenu: showsAsMenu) {
                Section {
                    overviewRow
                } header: {
                    if !showsAsMenu { sidebarSectionHeader("Fleet") }
                }

                Section {
                    #if os(macOS)
                    // Native outline section headers flatten interactive children into
                    // an AXHeading. Keep this visually identical heading in list content
                    // so Add remains a real keyboard- and VoiceOver-accessible Button.
                    minerSectionHeading
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                    #else
                    if showsAsMenu {
                        minerSectionHeading
                            .modifier(FleetMenuRowInsets(enabled: true))
                    }
                    #endif
                    if showsAsMenu && store.visibleDevices.count > 1 {
                        minerSearch(identifier: "fleetMenu.search", count: results.count)
                            .modifier(FleetMenuRowInsets(enabled: true))
                    }
                    ForEach(results) { device in
                        sidebarDestinationRow(.miner(device.id)) {
                            MinerSidebarRow(
                                device: device,
                                snapshot: store.snapshots[device.id],
                                isDemo: store.isDemo,
                                isLive: store.liveConnectedDeviceIDs.contains(device.id),
                                wrapsName: showsAsMenu
                            )
                        }
                    }
                    if results.isEmpty {
                        if store.visibleDevices.isEmpty {
                            emptyMinerRow
                        } else {
                            noMinerMatches
                                .modifier(FleetMenuRowInsets(enabled: showsAsMenu))
                        }
                    }
                } header: {
                    #if os(iOS)
                    if !showsAsMenu { minerSectionHeading }
                    #endif
                }

                if isEssentials {
                    Section {
                        appSettingsRow
                        moreToolsDisclosure
                    } header: {
                        if showsAsMenu { sidebarSectionHeader("Tools") }
                    }
                }
                if !isEssentials || showsMoreTools {
                    analyticsSection
                    managementSection
                }
            }
            .scrollContentBackground(.hidden)
            .background(showsAsMenu ? FleetTheme.canvas : FleetTheme.sidebarSurface)
            .labelStyle(FleetSidebarLabelStyle())
            .fleetFont(.body)
            #if os(macOS)
            .environment(\.defaultMinListRowHeight, 44)
            #else
            .environment(\.defaultMinListRowHeight, showsAsMenu ? 44 : 32)
            #endif
            .modifier(FleetSidebarSearchModifier(text: $searchText, showsAsMenu: showsAsMenu))
            #if os(macOS)
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button("Find a miner", systemImage: "magnifyingglass") {
                        showsSidebarSearch = true
                        minerSearchFocused = true
                    }
                    .labelStyle(.iconOnly)
                    .fleetToolbarButton()
                    .keyboardShortcut("f", modifiers: .command)
                    .help("Find a miner (⌘F)")
                    .accessibilityIdentifier("sidebar.findMiner")
                }
                .fleetUnadornedToolbarBackground()
            }
            #endif

            FleetSidebarFooter(store: store, onRefresh: onRefresh, showsAsMenu: showsAsMenu)
        }
        #if os(macOS)
        .fleetMacSidebarSurface(fill: FleetTheme.sidebarSurface)
        #else
        .background(showsAsMenu ? FleetTheme.canvas : FleetTheme.sidebarSurface)
        #endif
        .fleetWindowToolbarChrome()
        .onChange(of: selection, initial: true) { _, current in
            revealSidebarDestination(current)
        }
        .onChange(of: isEssentials) { _, essentials in
            if essentials { revealSidebarDestination(selection) }
        }
        .sheet(isPresented: $confirmingDeleteAll) {
            FleetDeleteAllConfirmation(store: store) { selection = .overview }
        }
        .fleetDismissPresentationsOnNavigation { confirmingDeleteAll = false }
    }

    private var overviewRow: some View {
        sidebarDestinationRow(.overview) {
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
            }
        }
    }

    private func minerSearch(identifier: String, count: Int) -> some View {
        FleetSidebarMinerSearch(text: $searchText, isFocused: $minerSearchFocused,
                               resultCount: searchQuery.isEmpty ? nil : count, identifier: identifier)
    }

    private var noMinerMatches: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "magnifyingglass")
                .fleetFont(.subheadline, weight: .semibold)
                .foregroundStyle(FleetTheme.accent)
                .frame(width: 30, height: 30)
                .background(FleetTheme.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("No matching miners")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityIdentifier("sidebar.minerSearchEmpty")
                Text("Try a different name or address.")
                    .fleetFont(.footnote)
                    .foregroundStyle(FleetTheme.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fleetCard(padding: 12, border: FleetTheme.separator, cornerRadius: 12)
        .listRowBackground(Color.clear)
    }

    private var emptyMinerRow: some View {
        Button {
            showingAddMiner = true
        } label: {
            let label = Label("Add your first miner", systemImage: "plus.circle")
                .fleetFont(.subheadline)
            if showsAsMenu {
                label.modifier(FleetMenuRowSurface(featured: false))
            } else {
                label
            }
        }
        .modifier(FleetMenuRowInsets(enabled: showsAsMenu))
    }

    private func revealSidebarDestination(_ destination: FleetSidebarDestination?) {
        guard isEssentials, let destination,
              analyticsDestinations.contains(destination) || additionalDestinations.contains(destination) else { return }
        showsMoreTools = true
    }

    private var moreToolsDisclosure: some View {
        Button {
            showsMoreTools.toggle()
        } label: {
            let row = HStack(spacing: 8) {
                Label("More tools", systemImage: "ellipsis.circle")
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: showsMoreTools ? "chevron.up" : "chevron.down")
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(FleetTheme.ink)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            if showsAsMenu {
                row.modifier(FleetMenuRowSurface(featured: false))
            } else {
                row
            }
        }
        .buttonStyle(.plain)
        .modifier(FleetMenuRowInsets(enabled: showsAsMenu))
        .accessibilityValue(showsMoreTools ? "Expanded" : "Collapsed")
        .accessibilityIdentifier("sidebar.moreTools")
    }

    private var analyticsSection: some View {
        Section {
            sidebarDestinationRow(.network) { FleetSidebarTileLabel(title: "Network insights", destination: .network) }
            sidebarDestinationRow(.energy) { FleetSidebarTileLabel(title: "Energy & Efficiency", destination: .energy) }
            sidebarDestinationRow(.achievements) { FleetSidebarTileLabel(title: "Achievements", destination: .achievements) }
            sidebarDestinationRow(.reports) { FleetSidebarTileLabel(title: "Reports & Export", destination: .reports) }
        } header: {
            sidebarSectionHeader("Analytics & Insights")
        }
    }

    private var managementSection: some View {
        Section {
            sidebarDestinationRow(.backup) { FleetSidebarTileLabel(title: "Backup & Restore", destination: .backup) }
            if !isEssentials { appSettingsRow }
            sidebarDestinationRow(.about) { FleetSidebarTileLabel(title: "About Hash Fleet", destination: .about) }
            sidebarDestinationRow(.support) { FleetSidebarTileLabel(title: "Support Hash Fleet", destination: .support) }
        } header: {
            sidebarSectionHeader("Management")
        }
    }

    private var appSettingsRow: some View {
        sidebarDestinationRow(.monitoring) { FleetSidebarTileLabel(title: "App settings", destination: .monitoring) }
    }

    private var minerSectionHeading: some View {
        HStack {
            sidebarSectionHeader("Miners (\(store.visibleDevices.count))")
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                showingAddMiner = true
            } label: {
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
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("sidebar.addMiner")
            .help("Add a new miner")
            if !store.isDemo, !store.devices.isEmpty {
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
            }
        }
    }

    @ViewBuilder
    private func sidebarDestinationRow<Label: View>(
        _ destination: FleetSidebarDestination,
        @ViewBuilder label: () -> Label
    ) -> some View {
        #if os(macOS)
        Button {
            activate(destination)
        } label: {
            label()
                // Keep both text and trailing readings away from the rounded selection edge.
                .padding(FleetSurfaceSpacing.selection)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .background {
                    if selection == destination {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(FleetTheme.sidebarSelection)
                    }
                }
        }
        .buttonStyle(.plain)
        .selectionDisabled()
        .listRowBackground(Color.clear)
        .accessibilityAddTraits(selection == destination ? .isSelected : [])
        .focused($focusedDestination, equals: destination)
        .onMoveCommand { direction in moveSidebarFocus(direction, from: destination) }
        .accessibilityIdentifier("sidebar.destination.\(destination.id)")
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
    }

    private func activate(_ destination: FleetSidebarDestination) {
        if let onSelect {
            onSelect(destination)
        } else {
            selection = destination
        }
    }

    #if os(macOS)
    private func moveSidebarFocus(_ direction: MoveCommandDirection, from destination: FleetSidebarDestination) {
        let destinations = Self.sidebarFocusOrder(
            filteredDevices: filteredDevices.map(\.id),
            analytics: analyticsDestinations,
            isEssentials: isEssentials,
            showsMoreTools: showsMoreTools
        )
        guard let index = destinations.firstIndex(of: destination) else { return }
        let next: Int
        switch direction {
        case .up: next = max(0, index - 1)
        case .down: next = min(destinations.count - 1, index + 1)
        default: return
        }
        focusedDestination = destinations[next]
        activate(destinations[next])
    }

    /// The ordered keyboard focus list for the macOS sidebar. Pure, so it can be tested offline.
    static func sidebarFocusOrder(
        filteredDevices: [UUID],
        analytics: [FleetSidebarDestination],
        isEssentials: Bool,
        showsMoreTools: Bool
    ) -> [FleetSidebarDestination] {
        var destinations: [FleetSidebarDestination] = [.overview] + filteredDevices.map { .miner($0) }
        if isEssentials { destinations.append(.monitoring) }
        if !isEssentials || showsMoreTools {
            destinations += analytics
            destinations.append(.backup)
            if !isEssentials { destinations.append(.monitoring) }
            destinations += [.about, .support]
        }
        return destinations
    }

    private func closeSidebarSearch() {
        searchText = ""
        showsSidebarSearch = false
        minerSearchFocused = false
    }
    #endif
}

private struct FleetSidebarMinerSearch: View {
    @Binding var text: String
    @FocusState.Binding var isFocused: Bool
    let resultCount: Int?
    let identifier: String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(isFocused ? FleetTheme.accent : FleetTheme.secondary)
                    .accessibilityHidden(true)
                TextField("Find a miner", text: $text,
                          prompt: Text("Find a miner").foregroundStyle(FleetTheme.secondary))
                    .textFieldStyle(.plain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .focused($isFocused)
                    .onSubmit { isFocused = false }
                    .foregroundStyle(FleetTheme.ink)
                    .accessibilityIdentifier(identifier)
                if !text.isEmpty {
                    Button("Clear search", systemImage: "xmark.circle.fill") { text = "" }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(FleetTheme.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("\(identifier).clear")
                }
            }
            .fleetFont(.subheadline)
            .padding(.leading, 12)
            .padding(.trailing, text.isEmpty ? 12 : 0)
            .frame(minHeight: 46)
            .background(FleetTheme.raised, in: shape)
            .overlay {
                shape.strokeBorder(isFocused ? FleetTheme.accent : FleetTheme.separator)
                    .allowsHitTesting(false)
            }
            if let resultCount {
                Text(resultCount == 1 ? "1 match" : "\(resultCount) matches")
                    .fleetFont(.footnote, weight: .medium)
                    .foregroundStyle(FleetTheme.secondary)
                    .accessibilityIdentifier("\(identifier).count")
                    .padding(.horizontal, 2)
            }
        }
    }
}

/// The same content and explicit selection state drive both targets. Native rows
/// are real Buttons with a themed selection surface, not AppKit accent-filled rows.
private struct FleetSidebarList<Content: View>: View {
    @Binding var selection: FleetSidebarDestination?
    let showsAsMenu: Bool
    @ViewBuilder var content: Content

    var body: some View {
        #if os(macOS)
        List { content }.listStyle(.sidebar)
        #else
        if showsAsMenu {
            List { content }
                .listStyle(.plain)
                .scrollDismissesKeyboard(.interactively)
        } else {
            List(selection: $selection) { content }.listStyle(.sidebar)
        }
        #endif
    }
}

private struct FleetSidebarSearchModifier: ViewModifier {
    @Binding var text: String
    let showsAsMenu: Bool

    func body(content: Content) -> some View {
        #if os(macOS)
        content
        #else
        if showsAsMenu {
            content
        } else {
            content.searchable(text: $text, placement: .sidebar, prompt: "Filter miners...")
        }
        #endif
    }
}

private struct FleetMenuRowInsets: ViewModifier {
    let enabled: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if enabled {
            content
                .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        } else {
            content
        }
    }
}

private struct FleetMenuRowSurface: ViewModifier {
    let featured: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: featured ? 18 : 12)
        return content
            .padding(.horizontal, featured ? 13 : 11)
            .padding(.vertical, featured ? 10 : 3)
            .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
            .background {
                if featured {
                    FleetWelcomeLighting(placement: .wideHero).clipShape(shape)
                } else {
                    shape.fill(FleetTheme.surface)
                }
            }
            .overlay {
                shape.strokeBorder(featured ? FleetWelcomeLighting.amber.opacity(0.30) : FleetTheme.separator)
                    .allowsHitTesting(false)
            }
            .contentShape(shape)
    }
}

private struct FleetSidebarLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon
                .font(.system(size: FleetLayout.sidebarIconSize, weight: .semibold))
                .frame(width: FleetLayout.sidebarIconWidth, alignment: .center)
            configuration.title
        }
    }
}
