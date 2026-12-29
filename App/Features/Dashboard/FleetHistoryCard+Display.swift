#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

/// Display inputs consumed by series labels and chart-kind membership.
struct FleetHistoryDeviceMetadata: Equatable, Sendable {
    let id: UUID
    let name: String
    let address: String
    let kind: MinerDevice.Kind
}

struct FleetHistoryPageIdentity: Equatable {
    let window: HistoryWindow
    let recentRange: FleetRecentRange
    let displayMode: FleetHistoryDisplay
    let kind: FleetHistoryKind
    let currentSignatures: [MinerHistorySignature]
    let storedSignatures: [MinerHistorySignature]
    let storedRevision: Int
    let deviceMetadata: [FleetHistoryDeviceMetadata]
}

final class FleetHistoryPageCache {
    private var identity: FleetHistoryPageIdentity?
    private var value: FleetHistoryCard.PageData?

    func resolve(
        _ identity: FleetHistoryPageIdentity,
        make: () -> FleetHistoryCard.PageData
    ) -> FleetHistoryCard.PageData {
        if self.identity == identity, let value { return value }
        let value = make()
        self.identity = identity
        self.value = value
        return value
    }
}

struct FleetHistoryRangeIdentity: Equatable {
    let kind: FleetHistoryKind
    let currentSignatures: [MinerHistorySignature]
    let storedSignatures: [MinerHistorySignature]
    let storedRevision: Int
}

/// Range controls can be evaluated many times during one native layout/navigation update.
/// Reuse their derived data without observing or mutating SwiftUI state during body evaluation.
final class FleetHistoryRangeCache {
    private var identity: FleetHistoryRangeIdentity?
    private var resolvedAt = Date.distantFuture
    private var expiration = Date.distantPast
    private var ranges: [FleetRecentRange] = []

    func resolve(
        _ identity: FleetHistoryRangeIdentity, now: Date,
        make: () -> (ranges: [FleetRecentRange], expiration: Date)
    ) -> [FleetRecentRange] {
        if self.identity == identity, now >= resolvedAt, now < expiration { return ranges }
        let result = make()
        self.identity = identity
        resolvedAt = now
        expiration = result.expiration
        ranges = result.ranges
        return ranges
    }
}

extension FleetHistoryCard {
    @ViewBuilder var numberFirstChartControls: some View {
        if numberFirstUsesRangeMenu {
            VStack(alignment: .leading, spacing: 4) {
                #if HASHFLEET_DESKTOP_ADAPTER
                desktopRangeMenuBar
                #else
                numberFirstRangeBar(columns: 2) {
                    essentialsRangeMenu
                    historyControlsButton
                }
                #endif
                if showsHistoryControls { savedHistoryOptions }
            }
        } else {
            #if HASHFLEET_DESKTOP_ADAPTER
            desktopRangeRail(compact: true)
            #else
            numberFirstRangeBar(columns: numberFirstHasSingleRangeRow ? 4 : 3) {
                recentRangeButtons
                historyDisplayControl
            }
            #endif
        }
    }

    private var numberFirstUsesRangeMenu: Bool { isEssentials || (isMinerDetail && selectedMetric != .hashrate) }
    private var numberFirstHasSingleRangeRow: Bool { numberFirstUsesRangeMenu || visibleRecentRanges.count < 4 }
    private var numberFirstRangeRailHeight: CGFloat { 24 }

    #if HASHFLEET_DESKTOP_ADAPTER
    private enum DesktopRangeEntry: Hashable, Identifiable {
        case recent(FleetRecentRange), options
        var id: Self { self }
    }

    private var desktopRangeCellWidth: Double { 65 }
    private var desktopRangePadding: Double { 4 }

    var desktopInlineRangeWidth: Double {
        let columns = numberFirstHasSingleRangeRow ? visibleRecentRanges.count + 1 : 3
        return Double(columns) * (desktopRangeCellWidth * max(1, desktopTextScale)).rounded(.up) + 2 * desktopRangePadding
    }

    private func desktopRangeRail(compact: Bool) -> some View {
        let entries = visibleRecentRanges.map(DesktopRangeEntry.recent) + [.options]
        let useRail = compact && numberFirstHasSingleRangeRow
        return DesktopAdaptiveGrid(entries, minimumWidth: desktopRangeCellWidth, columnSpacing: 0, rowSpacing: 0,
                                   maximumColumns: numberFirstHasSingleRangeRow ? entries.count : 3,
                                   scalesMinimumWidth: true) { entry in
            switch entry {
            case .recent(let range):
                let selected = selectedWindow == .daily && recentRange == range
                DesktopFleetHistorySegment(
                    title: range.rawValue, name: range.rangeTitle, selected: selected,
                    identifier: "dashboard.historyRange.\(range.identifier)",
                    mark: selected ? .check : nil, individualSurface: !useRail
                ) {
                    recentRange = range
                    selectedWindow = .daily
                }
            case .options:
                historyDisplayControl
            }
        }
        .background {
            if useRail {
                // Only paint a continuous track when every segment fits the same row.
                GeometryReader { proxy in
                    if proxy.size.height < 88 {
                        Capsule().fill(FleetTheme.raised)
                            .frame(height: min(44, max(numberFirstRangeRailHeight, 18 * desktopTextScale)))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    }
                }
            }
        }
        .desktopSidebarText(id: "dashboard.historyRanges")
    }

    private var desktopRangeMenuBar: some View {
        FleetHorizontalFit {
            HStack(spacing: 10) {
                essentialsRangeMenu
                historyControlsButton
            }
        } fallback: {
            VStack(alignment: .leading, spacing: 0) {
                essentialsRangeMenu
                historyControlsButton
            }
        }
        .desktopSidebarText(id: "dashboard.historyRanges")
    }
    #else

    /// Keep the native button and menu semantics. The segmented style is only the bar that holds them.
    private func numberFirstRangeBar<Controls: View>(
        columns: Int, @ViewBuilder controls: () -> Controls
    ) -> some View {
        let tracks = Array(repeating: GridItem(.flexible(minimum: 44), spacing: 0), count: columns)
        return LazyVGrid(columns: tracks, spacing: 0, content: controls)
            .frame(maxWidth: .infinity)
            .background {
                if numberFirstHasSingleRangeRow {
                    Capsule().fill(FleetTheme.raised).frame(height: numberFirstRangeRailHeight)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Hashrate chart controls")
            .accessibilityIdentifier("dashboard.historyRanges")
    }

    // When additional recent ranges need two rows, draw each capsule on its own button
    // rather than painting one tall block behind the whole grid.
    private func numberFirstSegment(_ title: String, selected: Bool, symbol: String? = nil,
                                    compactTitle: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let compactTitle {
                ViewThatFits(in: .horizontal) {
                    Text(title).fixedSize(horizontal: true, vertical: false)
                    Text(compactTitle)
                }
            } else {
                Text(title)
            }
            if let symbol {
                Image(systemName: symbol)
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
        }
        .fleetFont(.caption, weight: selected ? .semibold : .medium)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .dynamicTypeSize(numberFirstChartLabelSize)
        #endif
        .foregroundStyle(selected ? chartInk : chartSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 5)
        .frame(maxWidth: .infinity, minHeight: numberFirstRangeRailHeight)
        .background {
            if selected { Capsule().fill(chartInk.opacity(0.13)).padding(2) }
        }
        .background {
            if !numberFirstHasSingleRangeRow {
                Capsule().fill(FleetTheme.raised).padding(.horizontal, 2)
            }
        }
        .frame(minWidth: 44, minHeight: 44)
        .contentShape(Rectangle())
    }
    #endif

    var essentialsHistoryControls: some View {
        VStack(alignment: .leading, spacing: 4) {
            #if HASHFLEET_DESKTOP_ADAPTER
            desktopRangeMenuBar
            #else
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    essentialsRangeMenu.fixedSize(horizontal: true, vertical: false)
                    historyControlsButton.fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: 0) {
                    essentialsRangeMenu
                    historyControlsButton
                }
            }
            #endif
            if showsHistoryControls { savedHistoryOptions }
        }
    }

    var savedHistoryOptions: some View {
        VStack(alignment: .leading, spacing: 6) {
            if chartDevices.count > 1 {
                #if HASHFLEET_DESKTOP_ADAPTER
                Menu("Chart view: \(displayMode.title)") {
                    ForEach(FleetHistoryDisplay.allCases, id: \.self) { mode in
                        Button(mode == displayMode ? "✓ \(mode.title)" : mode.title) { displayMode = mode }
                    }
                }
                .desktopSidebarControl("Chart view", id: "dashboard.historyCompare", status: displayMode.title)
                #else
                FleetSettingsPicker(
                    "Chart view", valueTitle: displayMode.title, selection: $displayMode
                ) {
                    ForEach(FleetHistoryDisplay.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .accessibilityIdentifier("dashboard.historyCompare")
                #endif
            }
            Text("Saved history")
                .fleetFont(.caption, weight: .semibold)
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopSidebarText(id: "dashboard.historySaved", isHeading: true)
                #else
                .accessibilityAddTraits(.isHeader)
                #endif
            ForEach(HistoryWindow.savedRanges) { window in
                let selected = window == selectedWindow
                #if HASHFLEET_DESKTOP_ADAPTER
                Button(window.rangeTitle) { selectedWindow = window }
                    .desktopSidebarControl(window.rangeTitle, id: "dashboard.historyRange.\(window.identifier)",
                                           status: selected ? "Selected" : "")
                    .frame(minHeight: 44, alignment: .leading)
                #else
                Button { selectedWindow = window } label: {
                    Label(window.rangeTitle, systemImage: selected ? "checkmark" : "clock")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("dashboard.historyRange.\(window.identifier)")
                #endif
            }
        }
        .fleetFont(.subheadline)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        #if HASHFLEET_DESKTOP_ADAPTER
        .background { RoundedRectangle(cornerRadius: 10).fill(FleetTheme.raised) }
        #else
        .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 10))
        #endif
    }

    var essentialsRangeMenu: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Menu(numberFirst ? recentRange.rangeTitle : (isMinerDetail ? rangeTitle : "Range: \(rangeTitle)")) {
            ForEach(selectedMetric == .hashrate ? visibleRecentRanges : FleetRecentRange.allCases) { range in
                let selected = selectedWindow == .daily && range == recentRange
                Button(selected ? "✓ \(range.rangeTitle)" : range.rangeTitle) {
                    recentRange = range
                    selectedWindow = .daily
                    if numberFirst { showsHistoryControls = false }
                }
            }
        }
        .desktopSidebarControl("History time range", id: "dashboard.historyRangeMenu", status: rangeTitle)
        .frame(minHeight: 44)
        #else
        Menu {
            ForEach(selectedMetric == .hashrate ? visibleRecentRanges : FleetRecentRange.allCases) { range in
                let selected = selectedWindow == .daily && range == recentRange
                Button {
                    recentRange = range
                    selectedWindow = .daily
                    if numberFirst { showsHistoryControls = false }
                } label: {
                    Label(range.rangeTitle, systemImage: selected ? "checkmark" : "clock")
                }
                .accessibilityIdentifier("dashboard.historyRange.\(range.identifier)")
            }
        } label: {
            if numberFirst {
                numberFirstSegment(recentRange.rangeTitle, selected: !numberFirstHistorySelected,
                                   symbol: "chevron.down", compactTitle: recentRange.rawValue)
            } else {
                Label(isMinerDetail ? rangeTitle : "Range: \(rangeTitle)", systemImage: "clock")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(chartInk)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 10)
                    .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .fleetDesignedMenu()
        .accessibilityLabel("History time range")
        .accessibilityValue(numberFirst ? recentRange.rangeTitle : rangeTitle)
        .accessibilityAddTraits(numberFirst && !numberFirstHistorySelected ? .isSelected : [])
        .accessibilityIdentifier("dashboard.historyRangeMenu")
        #endif
    }

    var historyControlsButton: some View {
        let title = showsHistoryControls ? "Hide history options" : (isMinerDetail ? "View history" : "History options")
        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopFleetHistorySegment(
            title: numberFirst ? "History" : title, name: title, selected: numberFirstHistorySelected,
            identifier: "dashboard.viewHistory", mark: showsHistoryControls ? .up : .down,
            individualSurface: false, fillsWidth: false, status: showsHistoryControls ? "Expanded" : "Collapsed"
        ) { showsHistoryControls.toggle() }
        #else
        return Button { showsHistoryControls.toggle() } label: {
            if numberFirst {
                numberFirstSegment("History", selected: numberFirstHistorySelected,
                                   symbol: showsHistoryControls ? "chevron.up" : (selectedWindow != .daily ? "checkmark" : "chevron.down"))
            } else {
                Label(title, systemImage: showsHistoryControls ? "chevron.up" : "chevron.down")
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(chartAccent)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(showsHistoryControls ? "Expanded" : "Collapsed")
        .accessibilityAddTraits(numberFirst && numberFirstHistorySelected ? .isSelected : [])
        .accessibilityHint("Longer ranges and, when available, miner comparisons.")
        .accessibilityIdentifier("dashboard.viewHistory")
        #endif
    }

    private var numberFirstHistorySelected: Bool { selectedWindow != .daily || showsHistoryControls }

    /// Resolves the complete data needed by one history page in one page-body pass.
    /// The chart previously called `minerSeries` and fleet alignment again while building its
    /// segments, then repeated both operations for the same page's `series` and chart content.
    /// Keeping the paired result together avoids rebuilding the O(points × miners) aggregation
    /// while preserving the existing recorded-data and missing-sample rules.
    typealias PageData = (histories: [MinerHistorySeries], segments: [FleetHistorySegment]?)

    func pageData(for window: HistoryWindow) -> PageData {
        pageData(for: window, cache: pageDataCache)
    }

    /// Keeps cache resolution testable across view value copies without changing installed state.
    func pageData(for window: HistoryWindow, cache: FleetHistoryPageCache) -> PageData {
        cache.resolve(pageDataIdentity(for: window)) {
            buildPageData(for: window)
        }
    }

    private func pageDataIdentity(for window: HistoryWindow) -> FleetHistoryPageIdentity {
        FleetHistoryPageIdentity(
            window: window,
            recentRange: recentRange,
            displayMode: displayMode,
            kind: activeKind,
            currentSignatures: historySignatures,
            storedSignatures: devices.map {
                MinerHistorySignature(id: $0.id, history: databaseSeries[$0.id] ?? [])
            },
            storedRevision: databaseSeriesRevision,
            deviceMetadata: devices.map {
                FleetHistoryDeviceMetadata(id: $0.id, name: $0.name, address: $0.address, kind: $0.kind)
            }
        )
    }

    private func buildPageData(for window: HistoryWindow) -> PageData {
        let minerHistories = minerSeries(for: window)
        guard isFleetView else { return (minerHistories, nil) }

        let segments = FleetHistoryAggregation.segments(
            histories: minerHistories, expectedIDs: chartDevices.map(\.id)
        )
        let points = segments.flatMap(\.points)
        guard !points.isEmpty, let first = chartDevices.first else {
            return ([], segments)
        }
        let name = chartDevices.count == 1 ? first.name :
            (first.kind == .xmrig ? "CPU fleet" : "SHA-256 fleet")
        return ([MinerHistorySeries(id: first.id, name: name, points: points)], segments)
    }

    @ViewBuilder
    var windowControls: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        desktopRangeRail(compact: false)
            .fleetCard(padding: desktopRangePadding, fill: FleetTheme.raised, borderWidth: 0, cornerRadius: 8)
        #else
        if dynamicTypeSize.isAccessibilitySize {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 4) {
                recentRangeButtons
                historyDisplayControl
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 8).fill(FleetTheme.raised))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("History time range")
            .accessibilityIdentifier("dashboard.historyRanges")
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    recentRangeButtons
                    historyDisplayControl
                }
                .fixedSize(horizontal: true, vertical: false)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 4) {
                    recentRangeButtons
                    historyDisplayControl
                }
            }
            .padding(4)
            .background(RoundedRectangle(cornerRadius: 8).fill(FleetTheme.raised))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("History time range")
            .accessibilityIdentifier("dashboard.historyRanges")
        }
        #endif
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private var recentRangeButtons: some View {
        ForEach(visibleRecentRanges, id: \.self) { range in
            let selected = selectedWindow == .daily && recentRange == range
            Button {
                recentRange = range
                selectedWindow = .daily
            } label: {
                if numberFirst {
                    numberFirstSegment(range.rawValue, selected: selected, symbol: selected ? "checkmark" : nil)
                } else {
                    ZStack {
                        recentRangeText(range)
                            .foregroundStyle(selected ? chartAccent : chartSecondary)
                            .fleetPillPadding()
                            .frame(minWidth: 44, minHeight: 44)
                            .background(selected ? chartAccent.opacity(0.14) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 6))
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(numberFirst ? range.rangeTitle : "\(range.rawValue) history")
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier("dashboard.historyRange.\(range.identifier)")
        }
    }

    @ViewBuilder
    private func recentRangeText(_ range: FleetRecentRange) -> some View {
        if isMinerDetail {
            Text(range.rawValue)
                .font(.system(size: dynamicTypeSize.isAccessibilitySize ? 14 : 10,
                              weight: .semibold, design: .monospaced))
        } else {
            Text(range.rawValue).fleetFont(.footnote, weight: .semibold)
        }
    }
    #endif

    /// Keep the primary ranges available and reveal additional ranges as history accumulates.
    private var visibleRecentRanges: [FleetRecentRange] {
        let now = Date()
        let identity = FleetHistoryRangeIdentity(
            kind: activeKind,
            currentSignatures: historySignatures,
            storedSignatures: devices.map {
                MinerHistorySignature(id: $0.id, history: databaseSeries[$0.id] ?? [])
            },
            storedRevision: databaseSeriesRevision
        )
        return recentRangeCache.resolve(identity, now: now) {
            let points = chartDevices.flatMap { device in
                FleetHistorySource.mergedPoints(
                    stored: databaseSeries[device.id] ?? [],
                    current: snapshots[device.id]?.history ?? [],
                    since: now.addingTimeInterval(-FleetRecentRange.day.interval),
                    until: now
                )
            }
            let sources = chartDevices.flatMap { device in
                [databaseSeries[device.id] ?? [], snapshots[device.id]?.history ?? []]
            }
            return (
                FleetHistoryPresentation.availableRecentRanges(for: points, now: now),
                FleetHistorySource.recentRangeExpiration(sources: sources, now: now)
            )
        }
    }

    func normalizeRecentRange() {
        let available = visibleRecentRanges
        guard let fallback = available.last, !available.contains(recentRange) else { return }
        recentRange = fallback
    }

    @ViewBuilder
    var historyDisplayControl: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopFleetHistorySegment(
            title: numberFirst || selectedWindow == .daily ? "History" : selectedWindow.rangeTitle,
            name: historyDisplayAccessibilityLabel, selected: selectedWindow != .daily,
            identifier: "dashboard.historyDisplay", mark: selectedWindow == .daily ? .down : .check,
            individualSurface: !numberFirstHasSingleRangeRow, status: historyDisplayValue
        ) { isHistoryOptionsPresented = true }
        .sheet(isPresented: $isHistoryOptionsPresented) {
            historyOptionsSheet
        }
        #else
        Button { isHistoryOptionsPresented = true } label: {
            historyDisplayLabel
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isHistoryOptionsPresented) {
            historyOptionsSheet
        }
        .accessibilityLabel(historyDisplayAccessibilityLabel)
        .accessibilityValue(historyDisplayValue)
        .accessibilityAddTraits(numberFirst && selectedWindow != .daily ? .isSelected : [])
        .accessibilityIdentifier("dashboard.historyDisplay")
        #endif
    }

    var historyOptionsSheet: some View {
        FleetHistoryOptionsSheet(
            showsComparison: chartDevices.count > 1,
            window: $selectedWindow,
            displayMode: $displayMode
        )
    }

    private var historyDisplayValue: String {
        if numberFirst && isMinerDetail { return rangeTitle }
        return numberFirst && selectedWindow != .daily ? "\(selectedWindow.rangeTitle), \(displayMode.title)" : displayMode.title
    }

    private var historyDisplayAccessibilityLabel: String {
        numberFirst && isMinerDetail ? "Longer history" : "Chart view and longer history"
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    @ViewBuilder private var historyDisplayLabel: some View {
        if numberFirst {
            let selected = selectedWindow != .daily
            numberFirstSegment("History", selected: selected, symbol: selected ? "checkmark" : "chevron.down")
        } else {
            originalHistoryDisplayLabel
        }
    }

    private var originalHistoryDisplayLabel: some View {
        ZStack {
            Group {
                if isMinerDetail {
                    Image(systemName: "ellipsis")
                        .font(.system(size: dynamicTypeSize.isAccessibilitySize ? 14 : 11, weight: .semibold))
                } else {
                    Text(selectedWindow == .daily ? "History" : selectedWindow.rangeTitle)
                        .fleetFont(.footnote, weight: .semibold)
                }
            }
                .fleetPillPadding()
                .frame(minWidth: 44, minHeight: 44)
                .foregroundStyle(selectedWindow == .daily ? chartSecondary : chartAccent)
                .background(
                    selectedWindow == .daily ? Color.clear : chartAccent.opacity(0.14),
                    in: RoundedRectangle(cornerRadius: 6)
                )
        }
            .frame(minWidth: 44, minHeight: 44)
            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
            .contentShape(Rectangle())
    }
    #endif

    func chartSegments(for window: HistoryWindow) -> [FleetHistorySegment]? {
        pageData(for: window).segments
    }
    func series(for window: HistoryWindow) -> [MinerHistorySeries] {
        pageData(for: window).histories
    }
}
