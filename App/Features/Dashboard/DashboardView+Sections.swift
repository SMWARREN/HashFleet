#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif
import HashFleetCore

/// Dashboard content sections and rows: header, search, hero context, miner cards, and footer.
extension DashboardView {
    internal func dashboardContent(viewportWidth: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: usesNumberFirstOverview ? 0 : 8) {
            #if HASHFLEET_DESKTOP_ADAPTER
            if store.isDemo { demoNotice }
            #else
            if store.isPoolIconDemo {
                let width = min(viewportWidth, FleetLayout.dashboardContentWidth) - 2 * FleetLayout.pagePadding
                AnyView(poolIconDemoGallery(width: width))
            } else if store.isDemo {
                demoNotice
            }
            #endif
            if store.visibleDevices.isEmpty {
                welcomeContent(width: max(0, min(1120, viewportWidth - 2 * FleetLayout.pagePadding)))
            } else {
                populatedContent(viewportWidth: viewportWidth)
            }
        }
        .fleetPageContainer(
            compactMaxWidth: FleetLayout.dashboardContentWidth
        )
        #if !HASHFLEET_DESKTOP_ADAPTER
        .onGeometryChange(for: Int.self) { geometry in
            let offset = -geometry.frame(in: .named("dashboardScroll")).minY
            return offset < -35 ? -1 : (offset > 90 ? 1 : 0)
        } action: { position in
            if position == -1 { showsSearch = true }
            if position == 1 && searchText.isEmpty && !searchIsFocused { showsSearch = false }
        }
        #endif
    }

    private func populatedContent(viewportWidth: CGFloat) -> some View {
        let headlineKind = FleetHistoryKind.available(in: store.visibleDevices).first ?? .sha256
        let layout = FleetOverviewLayout(
            viewportWidth: Double(viewportWidth),
            compactThreshold: Double(FleetLayout.tier1Threshold),
            pagePadding: Double(FleetLayout.pagePadding),
            usesDesktopLayout: FleetLayout.isMac,
            isAccessibilitySize: overviewUsesLargeText,
            usesDemoPresentation: usesDemoDashboardPresentation,
            usesSavedFleetOverview: usesSavedFleetOverview,
            usesNumberFirstOverview: usesNumberFirstOverview
        )
        return FleetOverviewSections(layout: layout) {
            #if !HASHFLEET_DESKTOP_ADAPTER
            // Large text and VoiceOver keep the complete per-miner summary before the chart.
            if dashboardMode == .full && !FleetLayout.isMac
                && (voiceOver || (!usesNumberFirstOverview && dynamicTypeSize.isAccessibilitySize)) {
                FleetStatusTicker(fleet: store)
                    .fleetCard(padding: FleetLayout.cardPadding, fill: FleetTheme.raised)
            }
            #else
            EmptyView() // The Mac reference never places the phone ticker here.
            #endif
        } notice: {
            if !store.isDemo && (store.isReconnecting || populatedFleetHasErrors) {
                fleetOverviewNotice
                    .fleetOverviewID("dashboard.bitsy")
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .fleetStaggeredEntrance(index: 0, reduceMotion: reduceMotion)
                    #endif
            }
        } hero: {
            overviewHero(kind: headlineKind, compact: layout.compact, paired: layout.paired)
        } alerts: {
            overviewAlerts
        } history: {
            overviewHistory(compact: layout.compact, paired: layout.paired)
        } miners: {
            overviewMiners(viewportWidth: viewportWidth)
        } comparison: {
            if dashboardMode == .full && headlineKind == .sha256 {
                fleetHashrateComparison
            }
        } chain: {
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetChainCard(fleet: store, insights: insights, compact: layout.compact,
                           adaptiveSurface: usesAdaptiveOverviewSurfaces,
                           onOpenNetwork: { onSelectSidebarDestination?(.network) })
            #else
            FleetChainCard(fleet: store, insights: insights, compact: layout.compact, adaptiveSurface: usesAdaptiveOverviewSurfaces)
                .fleetTourTarget("guide.chain")
                .fleetStaggeredEntrance(index: 5, reduceMotion: reduceMotion)
            #endif
        } errors: {
            if dashboardMode == .essentials {
                fleetErrorSummary
            }
        } secondary: {
            if dashboardMode == .full {
                AnyView(secondaryOverview(wide: isWideDashboard(viewportWidth)))
            } else {
                AnyView(essentialsFleetDetails(compact: layout.compact, wide: isWideDashboard(viewportWidth)))
            }
        } footer: {
            footer
                #if !HASHFLEET_DESKTOP_ADAPTER
                .fleetStaggeredEntrance(index: 11, reduceMotion: reduceMotion)
                #endif
        }
    }

    private func overviewHero(kind: FleetHistoryKind, compact: Bool, paired: Bool) -> some View {
        let reading = kind.totals(devices: store.visibleDevices, snapshots: store.snapshots)
        return FleetHeroCard(
            hashrate: reading.hashrate,
            power: store.powerReading,
            onlineCount: store.onlineCount,
            deviceCount: store.visibleDevices.count,
            isDemo: store.isDemo,
            isRefreshing: store.isRefreshing,
            isInitialLoading: !store.isDemo && kind.devices(in: store.visibleDevices).allSatisfy { device in
                let snapshot = store.snapshots[device.id]
                return snapshot?.isReconnecting == true
                    || MinerLoadingPolicy.shouldShowSkeleton(info: snapshot?.info, error: snapshot?.error, isDemo: store.isDemo)
            },
            realtimeMonitoring: store.preferences.realtimeMonitoring,
            liveConnectionCount: store.liveConnectedDeviceIDs.count,
            liveFallbackCount: store.liveConnectionErrors.count,
            sourceTitle: kind.title,
            compact: compact,
            numberFirst: usesNumberFirstOverview,
            adaptiveSurface: usesAdaptiveOverviewSurfaces,
            fillsRow: paired
        )
        .fleetTourTarget("guide.hero")
        #if !HASHFLEET_DESKTOP_ADAPTER
        .fleetStaggeredEntrance(index: 1, reduceMotion: reduceMotion)
        #endif
    }

    private func overviewHistory(compact: Bool, paired: Bool) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let savedHistoryAllowed = allowsSavedHistory
        #else
        let savedHistoryAllowed = true
        #endif
        return FleetHistoryCard(
            devices: store.visibleDevices,
            snapshots: store.snapshots,
            isDemo: store.isDemo,
            initialRecentRange: .oneMinute,
            isCompactDashboard: compact,
            dashboardMode: dashboardMode,
            numberFirst: usesNumberFirstOverview,
            adaptiveSurface: usesAdaptiveOverviewSurfaces,
            fillsRow: paired,
            allowsSavedHistory: savedHistoryAllowed
        )
        .fleetOverviewID("dashboard.history")
        .fleetTourTarget("guide.history")
        #if !HASHFLEET_DESKTOP_ADAPTER
        .fleetStaggeredEntrance(index: 4, reduceMotion: reduceMotion)
        #endif
    }

    @ViewBuilder private var overviewAlerts: some View {
        if dashboardMode == .full {
            fleetErrorSummary
                #if !HASHFLEET_DESKTOP_ADAPTER
                .fleetStaggeredEntrance(index: 2, reduceMotion: reduceMotion)
                #endif
            cpuHashrate
                #if !HASHFLEET_DESKTOP_ADAPTER
                .fleetStaggeredEntrance(index: 3, reduceMotion: reduceMotion)
                #endif
        } else {
            reportedFleetAlerts
        }
    }

    private func overviewMiners(viewportWidth: CGFloat) -> AnyView {
        #if HASHFLEET_DESKTOP_ADAPTER
        AnyView(minersSection(viewportWidth: viewportWidth))
        #else
        AnyView(minersSection(viewportWidth: viewportWidth)
            .id("fleet-miners")
            .fleetStaggeredEntrance(index: 6, reduceMotion: reduceMotion))
        #endif
    }

    private var usesSavedFleetOverview: Bool { !store.isDemo && usesNumberFirstOverview }

    private var usesAdaptiveOverviewSurfaces: Bool {
        usesSavedFleetOverview || usesDemoDashboardPresentation || store.isPoolIconDemo
    }

    private var fleetHashrateComparison: some View {
        FleetHashrateShareStrip(
            slices: FleetHashrateShare.slices(devices: store.visibleDevices, snapshots: store.snapshots),
            adaptiveSurface: usesAdaptiveOverviewSurfaces
        )
    }

    private func essentialsFleetDetails(compact: Bool, wide: Bool) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        return VStack(alignment: .leading, spacing: 0) {
            Button { showsFleetDetails.toggle() } label: {
                DesktopMeasuredControlLabel {
                    HStack(spacing: 8) {
                        FleetOverviewGlyph(kind: showsFleetDetails ? .up : .down)
                        Text("More fleet details").fleetFont(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
            }
            .desktopSidebarControl("More fleet details", id: "dashboard.fleetDetails",
                                   status: showsFleetDetails ? "Expanded" : "Collapsed")
            .buttonStyle(.plain)
            if showsFleetDetails { fleetDetailSections(wide: wide) }
        }
        .fleetCard(padding: FleetSurfaceSpacing.cardInset)
        #else
        DisclosureGroup(isExpanded: $showsFleetDetails) {
            fleetDetailSections(wide: wide)
        } label: {
            Text("More fleet details")
                .fleetFont(.headline)
                .foregroundStyle(FleetTheme.ink)
                .frame(minHeight: 44)
        }
        .fleetCard(padding: FleetSurfaceSpacing.cardInset)
        .accessibilityIdentifier("dashboard.fleetDetails")
        #endif
    }

    private func fleetDetailSections(wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            cpuHashrate
            secondaryOverview(wide: wide)
        }
        .padding(.top, 8)
    }

    @ViewBuilder
    private var cpuHashrate: some View {
        if FleetHistoryKind.available(in: store.visibleDevices).count > 1 {
            let cpu = FleetHistoryKind.cpu.totals(devices: store.visibleDevices, snapshots: store.snapshots).hashrate
            FleetMetricCard(.init(
                title: "CPU · XMRig",
                value: cpu.hasReading ? FleetFormat.hashrate(cpu.value) : "—",
                unit: cpu.hasReading ? FleetFormat.hashrateUnit(cpu.value) : "",
                symbol: "cpu",
                caption: "Separate from SHA-256. " + (FleetReadingCaption.hashrate(cpu) ?? "Reported CPU rate."),
                identifier: "dashboard.cpuHashrate",
                accessibleValue: cpu.hasReading ? FleetFormat.hashrateWithUnit(cpu.value) : "Not reported"
            ))
        }
    }

    @ViewBuilder
    private func secondaryOverview(wide: Bool) -> some View {
        #if !HASHFLEET_DESKTOP_ADAPTER
        if !FleetLayout.isMac {
            fleetToolsSection.fleetStaggeredEntrance(index: 7, reduceMotion: reduceMotion)
        }
        #endif
        dashboardPair(wide: wide) {
            FleetBestShareCard(
                devices: store.visibleDevices, snapshots: store.snapshots,
                bestShareObservations: store.bestShareObservations, isDemo: store.isDemo, isCompact: true
            )
            #if !HASHFLEET_DESKTOP_ADAPTER
            .fleetStaggeredEntrance(index: 8, reduceMotion: reduceMotion)
            #endif
        } trailing: {
            #if HASHFLEET_DESKTOP_ADAPTER
            FleetMilestonesCard(
                devices: store.visibleDevices, snapshots: store.snapshots,
                blockObservations: store.blockObservations, latestBlockEvent: store.latestBlockFoundEvent,
                isDemo: store.isDemo, openAchievements: { routeToDashboardPage(.achievements) },
                database: allowsSavedHistory && !store.isDemo && !store.visibleDevices.isEmpty ? .shared : nil
            )
            #else
            FleetMilestonesCard(
                devices: store.visibleDevices, snapshots: store.snapshots,
                blockObservations: store.blockObservations, latestBlockEvent: store.latestBlockFoundEvent,
                isDemo: store.isDemo, openAchievements: { routeToDashboardPage(.achievements) }
            )
            .fleetStaggeredEntrance(index: 9, reduceMotion: reduceMotion)
            #endif
        }
        summaryMetrics(wide: wide)
            #if !HASHFLEET_DESKTOP_ADAPTER
            .fleetStaggeredEntrance(index: 10, reduceMotion: reduceMotion)
            #endif
    }

    @ViewBuilder
    private var reportedFleetAlerts: some View {
        let reports = store.visibleDevices.compactMap { miner -> (MinerDevice, MinerReportedAlerts)? in
            guard let snapshot = store.snapshots[miner.id], !snapshot.isCached, !snapshot.isReconnecting,
                  snapshot.error == nil, let info = snapshot.info, let alerts = MinerReportedAlerts(info: info)
            else { return nil }
            return (miner, alerts)
        }
        if !reports.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                #if HASHFLEET_DESKTOP_ADAPTER
                HStack(spacing: 6) {
                    FleetOverviewGlyph(kind: .warning, tint: FleetTheme.warning)
                    Text(store.isDemo ? "Sample miner alerts" : "Miner alerts")
                        .fleetOverviewID("dashboard.minerAlerts.title", heading: true)
                }.fleetFont(.headline)
                #else
                Label(store.isDemo ? "Sample miner alerts" : "Miner alerts", systemImage: "exclamationmark.triangle")
                    .fleetFont(.headline).accessibilityAddTraits(.isHeader)
                #endif
                ForEach(reports, id: \.0.id) { miner, alerts in
                    ForEach(Array(alerts.messages.enumerated()), id: \.offset) { _, message in
                        Text("\(miner.name): \(message)")
                            .fleetFont(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .fleetOverviewInk(FleetTheme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: FleetSurfaceSpacing.cardInset, fill: FleetTheme.warning.opacity(0.10))
        }
    }

    private var populatedFleetHasErrors: Bool {
        attentionSummary.hasUnreachable
    }

    private var fleetOverviewNoticeText: String {
        if store.isReconnecting {
            return "Updating miner readings"
        }
        if populatedFleetHasErrors {
            return "Some miner readings need attention"
        }
        return "Latest miner readings"
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private var fleetOverviewNoticeSymbol: String {
        if store.isReconnecting { return "arrow.triangle.2.circlepath" }
        return populatedFleetHasErrors ? "exclamationmark.triangle" : "checkmark.circle"
    }
    #endif

    private var fleetOverviewNotice: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        HStack(spacing: 6) {
            FleetOverviewGlyph(kind: store.isReconnecting ? .refreshing : (populatedFleetHasErrors ? .warning : .check),
                               tint: FleetTheme.accent)
            Text(fleetOverviewNoticeText)
        }
        .fleetFont(.footnote, weight: .semibold)
        .foregroundColor(FleetTheme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 2)
        .fleetCard(padding: 10, fill: FleetTheme.raised, border: FleetTheme.accent.opacity(0.28), cornerRadius: 14)
        #else
        Label(fleetOverviewNoticeText, systemImage: fleetOverviewNoticeSymbol)
            .fleetFont(.footnote, weight: .semibold)
            .foregroundStyle(FleetTheme.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(FleetTheme.accent.opacity(0.28), lineWidth: 1)
            }
        #endif
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    @ToolbarContentBuilder
    internal var brandToolbarItem: some ToolbarContent {
        if !FleetLayout.isMac {
            ToolbarItem(placement: FleetToolbarLocation.leading) {
                Button {
                    if let onToggleSidebar {
                        onToggleSidebar()
                    } else {
                        showingSideMenu = true
                    }
                } label: {
                    FleetHeaderArtwork()
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(onToggleSidebar == nil ? "Fleet tools" : "Toggle fleet sidebar")
                .accessibilityHint(
                    onToggleSidebar == nil
                        ? "Opens miners, insights, reports, backup, and settings."
                        : "Shows or hides the fleet navigation sidebar."
                )
                .accessibilityIdentifier("dashboard.headerLogoButton")
                .help(onToggleSidebar == nil ? "Fleet tools" : "Toggle fleet sidebar")
            }
        }
    }

    internal var minerSearch: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").accessibilityHidden(true)
            TextField("Find a miner", text: $searchText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($searchIsFocused)
                .onSubmit { searchIsFocused = false }
                .accessibilityIdentifier("dashboard.search")
            if !searchText.isEmpty {
                Button("Clear search", systemImage: "xmark.circle.fill") { searchText = "" }
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
            }
        }
        .fleetFont(.subheadline)
        .lineLimit(1)
        .frame(maxWidth: .infinity, minHeight: 44)
    }
    #endif

    func summaryMetrics(wide: Bool) -> some View {
        let power = store.powerReading
        let efficiency = FleetHistoryKind.sha256.totals(devices: store.visibleDevices, snapshots: store.snapshots).efficiency
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopOverviewAxis(stacked: overviewUsesLargeText || !wide, rowSpacing: 12, stackSpacing: 12,
                                   rowAlignment: .top) {
            FleetMetricCard(.power(power)).frame(maxWidth: .infinity, alignment: .topLeading)
            FleetMetricCard(.efficiency(efficiency)).frame(maxWidth: .infinity, alignment: .topLeading)
        }
        #else
        let layout: AnyLayout
        if FleetLayout.isMac {
            layout = AnyLayout(FleetMinerDetailGrid(
                maximumColumns: dynamicTypeSize.isAccessibilitySize || !wide ? 1 : 2,
                minimumColumnWidth: 320, spacing: 12
            ))
        } else {
            layout = dynamicTypeSize.isAccessibilitySize || !wide
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        }
        return layout {
            FleetMetricCard(.power(power))
            FleetMetricCard(.efficiency(efficiency))
        }
        #endif
    }

    @ViewBuilder
    private func minersSection(viewportWidth: CGFloat) -> some View {
        let listSummary = dashboardListSummary
        let availableWidth = max(0, viewportWidth - (FleetLayout.pagePadding * 2))
        let preferredColumns = FleetLayout.isMac
            ? FleetLayout.macDashboardCardColumns(for: availableWidth, preferred: macMinerColumns)
            : FleetLayout.dashboardCardColumns(for: viewportWidth, regularSizeClass: !usesCompactHorizontalLayout)
        let columns = overviewUsesLargeText ? 1 : preferredColumns
        VStack(alignment: .leading, spacing: usesNumberFirstOverview ? 4 : 10) {
            minerSectionHeader(listSummary: listSummary, availableWidth: availableWidth, columns: columns)
            if filteredDevices.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    FleetOverviewGlyph(kind: searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .add : .find,
                                       tint: FleetTheme.accent, size: 20)
                    #else
                    Image(systemName: searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? "plus.circle"
                        : "magnifyingglass")
                        .fleetFont(.title3, weight: .semibold)
                        .foregroundStyle(FleetTheme.accent)
                        .accessibilityHidden(true)
                    #endif
                    Text(FleetDashboardListSummary.emptySearchTitle(for: searchText))
                        .fleetFont(.headline)
                    Text(FleetDashboardListSummary.emptySearchMessage(for: searchText))
                        .fleetFont(.subheadline)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fleetCard(padding: 18, fill: FleetTheme.surface)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .accessibilityElement(children: .combine)
                #endif
                .fleetOverviewID("dashboard.minerSearchEmpty")
            }
            minerCardsContainer(
                columns: columns,
                devices: filteredDevices
            )
            #if !HASHFLEET_DESKTOP_ADAPTER
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.24),
                value: filteredDevices.map { $0.id }
            )
            #endif
        }
    }

    @ViewBuilder
    private func minerSectionHeader(
        listSummary: FleetDashboardListSummary,
        availableWidth: CGFloat,
        columns: Int
    ) -> some View {
        let sampleCount = usesNumberFirstOverview && store.isDemo && searchText.isEmpty
            ? "\(store.visibleDevices.count) sample miners" : nil
        #if HASHFLEET_DESKTOP_ADAPTER
        // A single-column card layout does not imply a narrow section heading.
        let stackCommands = overviewUsesLargeText && (availableWidth < 600 || !usesDemoDashboardPresentation || !searchText.isEmpty)
        DesktopOverviewAxis(stacked: stackCommands, rowSpacing: usesNumberFirstOverview ? 8 : 12,
                            rowAlignment: usesNumberFirstOverview ? .center : .top) {
            minerSectionHeading(listSummary: listSummary, sampleCount: sampleCount)
            if !stackCommands { Spacer(minLength: 8) }
            if dashboardMode == .essentials && !store.isDemo {
                Button("Add miner", action: requestAddMiner)
                    .desktopSidebarControl("Add miner", id: "dashboard.essentialsAddMiner")
                    .frame(minHeight: 44)
            }
            minerSectionControls(availableWidth: availableWidth, columns: columns)
        }
        #else
        let layout =
            overviewTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: usesNumberFirstOverview ? .center : .top,
                                    spacing: usesNumberFirstOverview ? 8 : 12))
        layout {
            minerSectionHeading(listSummary: listSummary, sampleCount: sampleCount)
            if !overviewTypeSize.isAccessibilitySize {
                Spacer(minLength: 8)
            }
            if dashboardMode == .essentials && !store.isDemo {
                Button {
                    showingAddMiner = true
                } label: {
                    Label("Add miner", systemImage: "plus")
                        .fleetFont(.subheadline, weight: .semibold)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityIdentifier("dashboard.essentialsAddMiner")
            }
            minerSectionControls(availableWidth: availableWidth, columns: columns)
        }
        #endif
    }

    private func minerSectionHeading(listSummary: FleetDashboardListSummary, sampleCount: String?) -> some View {
        VStack(alignment: .leading, spacing: usesNumberFirstOverview ? 2 : 4) {
            Text(usesDemoDashboardPresentation ? "Sample miners" : "Your miners")
                .fleetOverviewID("dashboard.minerSectionTitle", heading: true)
                .fleetFont(usesNumberFirstOverview ? .headline : .title3, weight: .semibold)
            if !usesDemoDashboardPresentation || !searchText.isEmpty {
                Text(sampleCount ?? listSummary.subtitle)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .desktopTextAccessibility(id: "dashboard.minerSectionSubtitle", spokenText: sampleCount ?? listSummary.accessibilityLabel)
                    #else
                    .accessibilityLabel(sampleCount ?? listSummary.accessibilityLabel)
                    #endif
                    .fleetFont(usesNumberFirstOverview ? .footnote : .subheadline)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// Keep the control menus behind a stable type-erasure boundary on physical iOS 26.6.
    ///
    /// The nested menu labels and state-dependent branches otherwise become part of the
    /// already-large generic type produced by `minersSection`. On the affected device,
    /// Swift metadata resolution recurses through that type tree until the main-thread
    /// stack guard is hit during the first dashboard render.
    private func minerSectionControls(availableWidth: CGFloat, columns: Int) -> AnyView {
        AnyView(HStack(alignment: .center, spacing: 8) {
            minerDisplayButton
            if FleetLayout.isMac {
                #if HASHFLEET_DESKTOP_ADAPTER && os(Windows)
                DesktopMinerColumnPicker(fittingColumns: FleetLayout.macDashboardCardColumns(for: availableWidth, preferred: 0),
                                         columns: columns, preferred: $macMinerColumns)
                #elseif HASHFLEET_DESKTOP_ADAPTER
                Menu("Columns") {
                    Button(macMinerColumns == 0 ? "Automatic (selected)" : "Automatic") { macMinerColumns = 0 }
                    let fitting = FleetLayout.macDashboardCardColumns(for: availableWidth, preferred: 0)
                    ForEach(1...max(1, fitting), id: \.self) { limit in
                        Button("\(limit) \(limit == 1 ? "column" : "columns")" + (macMinerColumns == limit ? " (selected)" : "")) {
                            macMinerColumns = limit
                        }
                    }
                }
                #else
                FleetMacColumnPicker(scope: .dashboard,
                                     fittingColumns: FleetLayout.macDashboardCardColumns(for: availableWidth, preferred: 0),
                                     columns: columns, preferred: $macMinerColumns)
                #endif
            }

            if !store.visibleDevices.isEmpty {
                #if HASHFLEET_DESKTOP_ADAPTER
                Button(action: openDesktopMinerActions) {
                    FleetOverviewGlyph(kind: .more)
                        .frame(width: 34, height: 18)
                        .background { Capsule().fill(FleetTheme.raised) }
                        .frame(minWidth: 48, minHeight: 48)
                }
                .desktopSidebarControl("Miner actions", id: "dashboard.minerActions")
                .buttonStyle(.plain)
                #else
                Button {
                    showingMinerActions = true
                } label: {
                    Image(systemName: "ellipsis")
                        .fleetFont(.caption, weight: .semibold)
                        .foregroundStyle(FleetTheme.ink)
                        .fleetPillPadding()
                        .background(FleetTheme.raised, in: Capsule())
                        .frame(minWidth: 48, minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Miner actions")
                .accessibilityIdentifier("dashboard.minerActions")
                #endif
            }
        })
    }

    @ViewBuilder
    var fleetErrorSummary: some View {
        let unreachable = attentionSummary.unreachable
        let liveFallbacks = attentionSummary.liveFallbacks
        if !unreachable.isEmpty || !liveFallbacks.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                #if HASHFLEET_DESKTOP_ADAPTER
                HStack(spacing: 6) {
                    FleetOverviewGlyph(kind: .warning, tint: FleetTheme.warning)
                    Text("Fleet attention").fleetOverviewID("dashboard.errorSummaryTitle", heading: true)
                }.fleetFont(.headline).foregroundColor(FleetTheme.warning)
                #else
                Label("Fleet attention", systemImage: "exclamationmark.triangle.fill")
                    .fleetFont(.headline)
                    .foregroundStyle(FleetTheme.warning)
                #endif
                if !unreachable.isEmpty {
                    Text("\(unreachable.count) \(unreachable.count == 1 ? "miner is" : "miners are") unreachable.")
                        .fleetFont(.footnote, weight: .semibold)
                        .fleetOverviewInk(FleetTheme.warning)
                }
                ForEach(unreachable) { device in
                    if let error = store.snapshots[device.id]?.error {
                        #if HASHFLEET_DESKTOP_ADAPTER
                        Text("\(device.name): \(error)")
                            .fleetFont(.footnote)
                            .foregroundColor(FleetTheme.warning)
                            .fixedSize(horizontal: false, vertical: true)
                        #else
                        Label("\(device.name): \(error)", systemImage: "wifi.exclamationmark")
                            .fleetFont(.footnote)
                            .foregroundStyle(FleetTheme.warning)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)
                        #endif
                    }
                }
                if !liveFallbacks.isEmpty {
                    let minersWithUnavailableStream =
                        "\(liveFallbacks.count) \(liveFallbacks.count == 1 ? "miner has" : "miners have")"
                    Text(
                        "\(minersWithUnavailableStream) an unavailable live stream. " +
                            "HTTP refresh is still active."
                    )
                    .fleetFont(.footnote)
                    .fleetOverviewInk(FleetTheme.warning)
                }
                Text("Open the affected miner card for details. Last-known readings are labeled.")
                    .fleetFont(.caption)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .fleetCard(padding: FleetSurfaceSpacing.cardInset, fill: FleetTheme.warning.opacity(0.10))
            #if !HASHFLEET_DESKTOP_ADAPTER
            .accessibilityElement(children: .combine)
            #endif
            .fleetOverviewID("dashboard.errorSummary")
        }
    }

}
