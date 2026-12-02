import SwiftUI
import Charts
import HashFleetCore

struct FleetHistoryCard: View {
    let devices: [MinerDevice]
    let snapshots: [UUID: MinerSnapshot]
    let isDemo: Bool
    let database: MinerTelemetryDatabase?
    let isMinerDetail: Bool
    let isCompactDashboard: Bool
    let dashboardMode: FleetPreferences.DashboardMode
    let numberFirst: Bool
    let adaptiveSurface: Bool
    let fillsRow: Bool
    /// Miner detail only: a 24-hour uptime row rendered inside this card under the chart.
    var uptime: MinerUptimeHeatmap?
    /// The dashboard history card is a compact companion to the live hashrate card. Detail views
    /// still scale naturally through Dynamic Type, but the dashboard should not make the chart
    /// consume the height of a second hero card.
    @ScaledMetric(relativeTo: .body) var chartHeight: CGFloat = 92
    @ScaledMetric(relativeTo: .body) private var baseContentHeight: CGFloat = 112
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @State var selectedWindow: HistoryWindow = .daily
    @State var recentRange: FleetRecentRange
    @State private var selectedKind: FleetHistoryKind?
    @State var displayMode: FleetHistoryDisplay
    @State var showsHistoryControls = false
    @State var selectedMetric: MinerHistoryMetric = .hashrate

    init(devices: [MinerDevice], snapshots: [UUID: MinerSnapshot], isDemo: Bool,
         initialDisplay: FleetHistoryDisplay = .fleet, initialRecentRange: FleetRecentRange = .oneMinute,
         database: MinerTelemetryDatabase? = nil, isMinerDetail: Bool = false,
         isCompactDashboard: Bool = false, uptime: MinerUptimeHeatmap? = nil,
         dashboardMode: FleetPreferences.DashboardMode = .full, numberFirst: Bool = false,
         adaptiveSurface: Bool = false, fillsRow: Bool = false) {
        self.devices = devices
        self.snapshots = snapshots
        self.isDemo = isDemo
        self.database = database
        self.isMinerDetail = isMinerDetail
        self.isCompactDashboard = isCompactDashboard
        self.uptime = uptime
        self.dashboardMode = dashboardMode
        self.numberFirst = numberFirst
        self.adaptiveSurface = adaptiveSurface
        self.fillsRow = fillsRow
        _displayMode = State(initialValue: initialDisplay)
        _recentRange = State(initialValue: initialRecentRange)
        _isLoadingHistory = State(initialValue: !isDemo)
    }

    var isFleetView: Bool { displayMode == .fleet }
    var isEssentials: Bool { dashboardMode == .essentials }
    private var sensorDevice: MinerDevice? {
        guard isMinerDetail, devices.count == 1, let device = devices.first, device.kind != .xmrig else { return nil }
        return device
    }
    var showsSavedSensor: Bool { sensorDevice != nil && selectedMetric != .hashrate }

    /// Both dashboard and miner detail charts use the surrounding neutral theme roles. The
    /// top fleet summary remains the deliberately dark panel, so these cards stay distinct.
    var chartInk: Color { FleetTheme.ink }
    var chartSecondary: Color { FleetTheme.secondary }
    var chartAccent: Color { FleetTheme.accent }

    // The narrow plot and equal-width range rail have a finite label budget. Keep those
    // labels legible without limiting the primary readings, heading, or saved-history rows.
    var numberFirstChartLabelSize: DynamicTypeSize {
        numberFirst && isMinerDetail ? min(dynamicTypeSize, .xxxLarge) : dynamicTypeSize
    }

    var effectiveChartHeight: CGFloat {
        if isMinerDetail { return numberFirst ? min(chartHeight + 20, 144) : chartHeight }
        if dynamicTypeSize.isAccessibilitySize { return max(chartHeight, 136) }
        if numberFirst { return min(chartHeight, dynamicTypeSize >= .xLarge ? 104 : 92) }
        return min(chartHeight, isCompactDashboard ? 82 : 88)
    }

    private var effectiveBaseContentHeight: CGFloat {
        if isMinerDetail { return baseContentHeight }
        return min(baseContentHeight, isCompactDashboard ? 104 : 80)
    }

    /// The website's miner detail page shows one chart directly below the reading. It does not
    /// repeat the per-miner summary or a one-item legend that is useful only in fleet breakdowns.
    var isSingleMinerDetail: Bool {
        isMinerDetail && !isFleetView && chartDevices.count == 1
    }

    var activeKind: FleetHistoryKind {
        let available = FleetHistoryKind.available(in: devices)
        return selectedKind.flatMap { available.contains($0) ? $0 : nil } ?? available.first ?? .sha256
    }

    var chartDevices: [MinerDevice] { activeKind.devices(in: devices) }
    @State var rawSelectedDate: Date?
    @State var isHistoryOptionsPresented = false
    @State private var measuredPageHeight: CGFloat = 0
    @State var databaseSeries: [UUID: [HashratePoint]] = [:]
    @State var databaseSeriesRevision = 0
    @State private var isLoadingHistory = false
    @State var pageDataCache = FleetHistoryPageCache()
    @State var recentRangeCache = FleetHistoryRangeCache()

    var rangeHeading: String { selectedWindow == .daily ? recentRange.rawValue : selectedWindow.heading }
    var rangeTitle: String { selectedWindow == .daily ? recentRange.rangeTitle : selectedWindow.rangeTitle }

    /// Tracks history boundaries and timestamps so capped buffer rollovers (e.g. at 360 points)
    /// are detected even when `points.count` remains constant.
    var historySignatures: [MinerHistorySignature] {
        devices.map { device in
            let snap = snapshots[device.id]
            return MinerHistorySignature(
                id: device.id,
                history: snap?.history ?? [],
                updatedAt: snap?.updatedAt
            )
        }
    }

    var body: some View {
        // The selected window's page data feeds both the header unit and its page. Resolving it
        // once per body pass avoids repeating the merge and fleet alignment for the same window.
        let selectedPage: PageData? = devices.isEmpty || showsSavedSensor ? nil : pageData(for: selectedWindow)
        let activeSelection = selectedPage.flatMap { selection(for: $0.histories, window: selectedWindow) }
        VStack(alignment: .leading, spacing: numberFirst ? 4 : (isMinerDetail ? 8 : 5)) {
            VStack(alignment: .leading, spacing: numberFirst ? 2 : 5) {
                if numberFirst {
                    if isMinerDetail, sensorDevice != nil {
                        numberFirstMinerChartHeading
                    } else {
                        chartTitle
                    }
                    if !devices.isEmpty { numberFirstChartControls }
                } else if isEssentials || showsSavedSensor {
                    chartTitle
                    if !devices.isEmpty { essentialsHistoryControls }
                } else {
                    ViewThatFits(in: .horizontal) {
                        if !dynamicTypeSize.isAccessibilitySize {
                            HStack(alignment: .firstTextBaseline, spacing: 12) {
                                chartTitle.fixedSize()
                                Spacer(minLength: 0)
                                if !devices.isEmpty {
                                    windowControls.fixedSize(horizontal: true, vertical: false)
                                }
                            }
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            chartTitle
                            if !devices.isEmpty { windowControls }
                        }
                    }
                }
                if showsSavedSensor {
                    Text("\(rangeTitle) · \(selectedMetric.unit)")
                        .fleetFont(.caption2).foregroundStyle(chartSecondary)
                } else if isMinerDetail && !numberFirst {
                    Text((isDemo ? "Simulated hashrate history" : "Recorded hashrate history") + " · \(activeKind.title)")
                        .fleetFont(.caption2)
                        .foregroundStyle(chartSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("\(isEssentials ? rangeTitle : rangeHeading) · \(displayUnit(forHistories: selectedPage?.histories ?? []).rawValue)")
                        .fleetFont(.caption2, design: .monospaced)
                        .foregroundStyle(chartSecondary)
                } else {
                    let source = isDemo ? "Simulated hashrate history" : "Recorded hashrate history"
                    let unit = displayUnit(forHistories: selectedPage?.histories ?? []).rawValue
                    let period = isEssentials ? "" : "\(rangeHeading) · "
                    let savedPeriod = selectedWindow == .daily ? "" : "\(selectedWindow.rangeTitle) · "
                    Text(numberFirst ? "\(isDemo ? "Simulated" : "Recorded") · \(activeKind.title) · \(savedPeriod)\(unit)"
                         : "\(source) · \(activeKind.title) · \(period)\(unit)")
                        .fleetFont(numberFirst ? .caption : .footnote)
                        .dynamicTypeSize(numberFirstChartLabelSize)
                        .foregroundStyle(chartSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if sensorDevice != nil && !numberFirst { metricMenu }
            }
            .accessibilityElement(children: .contain)

            if devices.isEmpty {
                emptyState
            } else if showsSavedSensor, let device = sensorDevice {
                MinerSensorHistoryPlot(
                    deviceID: device.id, metric: selectedMetric, rangeTitle: rangeTitle,
                    interval: selectedWindow == .daily ? recentRange.interval : selectedWindow.interval,
                    observationMinute: snapshots[device.id]?.updatedAt.map { Int($0.timeIntervalSince1970 / 60) },
                    axisFormat: selectedWindow.axisFormat(recentRange: recentRange), isDemo: isDemo,
                    database: database ?? .shared, height: effectiveChartHeight,
                    onViewHashrate: {
                        selectedMetric = .hashrate
                        rawSelectedDate = nil
                    }
                )
            } else {
                if !isEssentials || showsHistoryControls { algorithmControls }
                windowPager(selectedPage: selectedPage, activeSelection: activeSelection)
                if let activeSelection {
                    selectedReading(activeSelection, window: selectedWindow)
                        .padding(.top, 4)
                }
                if !isFleetView && !isSingleMinerDetail, let histories = selectedPage?.histories, !histories.isEmpty {
                    historyLegend(for: histories, selection: activeSelection)
                }
                if isLoadingHistory {
                    Text("Loading saved readings…").fleetFont(.caption2).foregroundStyle(chartSecondary)
                }
                if isMinerDetail && !isSingleMinerDetail {
                    Text(isFleetView ? "Complete samples · aligned within 30s · gaps stay visible." :
                         "Recorded samples only. Gaps over 5 minutes are not connected.")
                        .fleetFont(.caption2)
                        .foregroundStyle(chartSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let uptime {
                    Divider().overlay(FleetTheme.separator.opacity(0.5)).padding(.top, 4)
                    uptime
                }
            }
        }
        .frame(maxHeight: fillsRow ? .infinity : nil, alignment: .center)
        .fleetCard(
            padding: adaptiveSurface || isMinerDetail ? 16 : (numberFirst ? 10 : FleetSurfaceSpacing.cardInset),
            fill: FleetTheme.surface,
            border: numberFirst && !adaptiveSurface && !isMinerDetail ? .clear : FleetTheme.separator,
            cornerRadius: adaptiveSurface || isMinerDetail ? 22 : 16
        )
        .padding(.horizontal, 0)
        .onChange(of: activeKind) { _, _ in
            rawSelectedDate = nil
        }
        .onChange(of: selectedWindow) { _, _ in
            rawSelectedDate = nil
        }
        .onChange(of: displayMode) { _, _ in
            rawSelectedDate = nil
        }
        .onChange(of: recentRange) { _, _ in
            rawSelectedDate = nil
        }
        .onChange(of: historySignatures) { _, _ in
            validateSelection()
        }
        .task(id: showsSavedSensor ? nil : FleetHistoryLoadIdentity(window: selectedWindow, devices: devices.map(\.id))) {
            guard !showsSavedSensor else { return }
            await loadHistoricalData(for: selectedWindow)
        }
    }
}

extension FleetHistoryCard {
    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "waveform.path")
                .fleetFont(.title)
                .foregroundStyle(chartAccent)
                .accessibilityHidden(true)
            Text("Your history will appear here over time.")
                .fleetFont(.subheadline, weight: .medium)
            Text("Readings appear here as your miners report in. Pull down to refresh.")
                .fleetFont(.footnote)
                .foregroundStyle(chartSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 140)
    }

    private func windowPager(selectedPage: PageData?, activeSelection: FleetChartSelection?) -> some View {
        Group {
            #if os(macOS)
            // Native Mac displays one page directly. Let its content determine its height,
            // rather than feeding its measured height back into its own frame. The fixed
            // height below exists only because the iOS paging TabView has no intrinsic height.
            staticHistoryPage(selectedPage: selectedPage, activeSelection: activeSelection)
            #else
            if isEssentials || dynamicTypeSize.isAccessibilitySize {
                staticHistoryPage(selectedPage: selectedPage, activeSelection: activeSelection)
            } else {
                TabView(selection: $selectedWindow) {
                    ForEach(HistoryWindow.allCases) { window in
                        periodPage(for: window, selectedPage: selectedPage, activeSelection: activeSelection)
                            .tag(window)
                            .accessibilityElement(children: .contain)
                            .accessibilityIdentifier("dashboard.historyWindow.\(window.identifier)")
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                // The readout and legend sit outside the pager so inspecting a point
                // doesn't change the height of the page that owns the gesture.
                .frame(height: max(measuredPageHeight, effectiveBaseContentHeight))
                .onPreferenceChange(HistoryPageHeightPreferenceKey.self) { height in
                    let rounded = height.rounded(.up)
                    if rounded > 0, abs(rounded - measuredPageHeight) >= 1 {
                        measuredPageHeight = rounded
                    }
                }
            }
            #endif
        }
        // Disable parent page swiping while a point is actively selected/scrubbed to eliminate gesture conflict
        .scrollDisabled(rawSelectedDate != nil)
        .accessibilityLabel(
            (isDemo ? "Simulated" : "Recorded") +
                (isFleetView ? " fleet hashrate history" : " hashrate history by miner")
        )
    }

    private func staticHistoryPage(selectedPage: PageData?, activeSelection: FleetChartSelection?) -> some View {
        periodPage(for: selectedWindow, selectedPage: selectedPage, activeSelection: activeSelection)
            .frame(minHeight: effectiveBaseContentHeight)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("dashboard.historyWindow.\(selectedWindow.identifier)")
    }

    @ViewBuilder
    private var algorithmControls: some View {
        let kinds = FleetHistoryKind.available(in: devices)
        if kinds.count > 1 {
            HStack(spacing: 8) {
                ForEach(kinds) { kind in
                    let selected = kind == activeKind
                    Button { selectedKind = kind } label: {
                        ZStack {
                            Text(kind.title)
                                .font(.system(
                                    size: dynamicTypeSize.isAccessibilitySize ? 14 : 10,
                                    weight: .semibold
                                ))
                                .fleetPillPadding()
                                .frame(minWidth: 44, minHeight: 44)
                                .foregroundStyle(selected ? chartAccent : chartSecondary)
                                .background(
                                    selected ? chartAccent.opacity(0.14) : Color.clear,
                                    in: RoundedRectangle(cornerRadius: 6)
                                )
                        }
                            .frame(minWidth: 44, minHeight: 44)
                            .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("dashboard.historyKind.\(kind.rawValue)")
                }
            }
            .padding(4)
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(FleetTheme.raised)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Hashrate chart source")
        }
    }

    @ViewBuilder
    private func periodPage(for window: HistoryWindow, selectedPage: PageData?, activeSelection: FleetChartSelection?) -> some View {
        // TabView keeps neighboring pages alive for swipe navigation. Keep those pages as empty
        // shells so their charts, stored-history merges, and fleet alignment are not rebuilt on
        // every dashboard observation update. The selected page is recomputed when the binding
        // changes, preserving the existing swipe behavior without building every chart at once.
        if window == selectedWindow, let selectedPage {
            periodPageContent(for: window, page: selectedPage, activeSelection: activeSelection)
        } else {
            Color.clear
        }
    }

    private func periodPageContent(for window: HistoryWindow, page: PageData, activeSelection: FleetChartSelection?) -> some View {
        let histories = page.histories

        return VStack(alignment: .leading, spacing: 8) {
            if !isFleetView && !isSingleMinerDetail {
                periodHeader(for: window, histories: histories)
            }

            if histories.isEmpty {
                if isLoadingHistory {
                    ProgressView("Loading saved readings…")
                        .frame(maxWidth: .infinity, minHeight: 140)
                } else {
                    emptyWindow(for: window)
                }
            } else {
                historyChart(histories, window: window, selection: activeSelection, segments: page.segments)

                if histories.allSatisfy({ $0.points.count == 1 }) {
                    Text("The first readings are in. More samples will show the trend.")
                        .fleetFont(.caption)
                        .foregroundStyle(chartSecondary)
                }

            }
        }
        .fixedSize(horizontal: false, vertical: true)
        #if !os(macOS)
        .background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: HistoryPageHeightPreferenceKey.self,
                    value: proxy.size.height
                )
            }
        )
        #endif
    }

    private func emptyWindow(for window: HistoryWindow) -> some View {
        let missingAlignment = isFleetView && !minerSeries(for: window).isEmpty
        let guidance = missingAlignment
            ? "A fleet total needs a reading from each miner within 30 seconds."
            : (window == .daily
               ? "Hashrate history appears as connected miners report readings."
               : "Longer ranges use telemetry saved on this device.")
        let layout = FleetLayout.isMac && !dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 14))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
        let buttonStyle = FleetPrimaryButtonStyle(tone: .secondary, size: .compact,
                                                  fullWidth: !FleetLayout.isMac || dynamicTypeSize.isAccessibilitySize)
        return layout {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: missingAlignment ? "square.stack.3d.up" : "chart.xyaxis.line")
                    .fleetFont(.headline, weight: .semibold)
                    .foregroundStyle(chartAccent)
                    .frame(width: 38, height: 38)
                    .background(chartAccent.opacity(0.11), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(missingAlignment ? "No complete fleet samples in this window." : "No readings in this time window yet.")
                        .fleetFont(.subheadline, weight: .semibold)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("dashboard.historyEmpty.title")
                    Text(guidance)
                        .fleetFont(.caption)
                        .foregroundStyle(chartSecondary)
                        .accessibilityIdentifier("dashboard.historyEmpty.guidance")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if missingAlignment {
                Button("View individual miners", systemImage: "cpu") { displayMode = .miners }
                    .buttonStyle(buttonStyle)
                    .accessibilityIdentifier("dashboard.historyEmpty.individual")
            } else if window != .daily {
                Button("Return to recent range", systemImage: "clock.arrow.circlepath") {
                    normalizeRecentRange()
                    selectedWindow = .daily
                    showsHistoryControls = false
                }
                .buttonStyle(buttonStyle)
                .accessibilityIdentifier("dashboard.historyEmpty.recent")
            }
        }
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
        .foregroundStyle(chartInk)
        .fleetCard(padding: 12, fill: FleetTheme.raised, border: chartAccent.opacity(0.18), cornerRadius: 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.historyEmpty")
    }

    private func selection(for histories: [MinerHistorySeries], window: HistoryWindow) -> FleetChartSelection? {
        guard let rawSelectedDate else { return nil }
        return FleetChartSelection.resolve(
            at: rawSelectedDate, in: histories, tolerance: window.selectionTolerance, clusterTolerance: 60
        )
    }

    private func validateSelection() {
        guard let raw = rawSelectedDate else { return }
        if !FleetChartSelection.isSelectionValid(
            at: raw, in: series(for: selectedWindow), tolerance: selectedWindow.selectionTolerance
        ) {
            rawSelectedDate = nil
        }
    }

    func periodSummary(for histories: [MinerHistorySeries]) -> String? {
        FleetHistoryPresentation.meanReading(in: histories).map { FleetFormat.hashrateWithUnit($0) }
    }

    func displayUnit(for window: HistoryWindow) -> HashrateUnit { displayUnit(forHistories: series(for: window)) }

    func displayUnit(forHistories histories: [MinerHistorySeries]) -> HashrateUnit {
        guard let maxGHs = histories.lazy.flatMap(\.points).map(\.value).filter({ $0.isFinite && $0 >= 0 }).max() else {
            return activeKind == .cpu ? .hashesPerSecond : .gigaHashesPerSecond
        }
        return FleetFormat.hashrateDisplayUnit(forGHs: maxGHs)
    }

    func minerSeries(for window: HistoryWindow) -> [MinerHistorySeries] {
        let now = Date()
        let interval = window == .daily ? recentRange.interval : window.interval
        return chartDevices.compactMap { device in
            let sourceInterval = window == .daily ? max(interval, FleetRecentRange.day.interval) : interval
            let sourcePoints = FleetHistorySource.mergedPoints(
                stored: databaseSeries[device.id] ?? [], current: window == .daily ? snapshots[device.id]?.history ?? [] : [],
                since: now.addingTimeInterval(-sourceInterval), until: now
            )
            let anchor = window == .daily ? sourcePoints.last?.date ?? now : now
            let cutoff = anchor.addingTimeInterval(-interval)
            let points = sourcePoints.filter { $0.date >= cutoff && $0.date <= anchor }
            guard !points.isEmpty else { return nil }
            let duplicateName = devices.contains { $0.id != device.id && $0.name == device.name }
            return MinerHistorySeries(id: device.id, name: duplicateName ? "\(device.name) · \(device.address)" : device.name, points: points)
        }
    }

    private func loadHistoricalData(for window: HistoryWindow) async {
        guard !isDemo else { normalizeRecentRange(); return }
        isLoadingHistory = true
        defer { if !Task.isCancelled { isLoadingHistory = false } }
        let now = Date()
        let results = await FleetHistorySource.load(
            devices: devices, since: now.addingTimeInterval(-window.interval), until: now, database: database ?? .shared
        )
        guard !Task.isCancelled else { return }
        databaseSeries = results
        databaseSeriesRevision += 1
        normalizeRecentRange()
    }

}
