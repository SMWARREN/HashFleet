#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
import Charts
#endif
import Foundation
import HashFleetCore

enum MinerHistoryMetric: String, CaseIterable, Identifiable {
    case hashrate, temperature, power

    var id: Self { self }
    var title: String { rawValue.capitalized }
    var unit: String { self == .temperature ? "°C" : "W" }
    private var spokenUnit: String { self == .temperature ? "degrees Celsius" : "watts" }

    func sensorValue(_ sample: MinerSensorHistorySample) -> Double? {
        switch self {
        case .hashrate: nil
        case .temperature: sample.temperature
        case .power: sample.power
        }
    }

    func label(_ value: Double, spoken: Bool = false) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0...1)))) \(spoken ? spokenUnit : unit)"
    }
}

struct MinerSensorHistoryPlot: View {
    let deviceID: UUID
    let metric: MinerHistoryMetric
    let rangeTitle: String
    let interval: TimeInterval
    let observationMinute: Int?
    let axisFormat: Date.FormatStyle
    let isDemo: Bool
    let database: MinerTelemetryDatabase?
    let height: CGFloat
    #if HASHFLEET_DESKTOP_ADAPTER
    var onViewHashrate: (@MainActor @Sendable () -> Void)?
    @Environment(\.desktopTextScale) private var textScale
    #else
    var onViewHashrate: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize
    #endif

    private struct Query: Equatable {
        let deviceID: UUID
        let interval: TimeInterval
        let observationMinute: Int?
        let databaseID: ObjectIdentifier?
    }

    private struct Result {
        let query: Query
        let span: ClosedRange<Date>
        let samples: [MinerSensorHistorySample]
    }

    @State private var result: Result?

    var body: some View {
        let query = Query(deviceID: deviceID, interval: interval, observationMinute: observationMinute,
                          databaseID: isDemo ? nil : database.map(ObjectIdentifier.init))
        VStack(alignment: .leading, spacing: 6) {
            if query.databaseID == nil {
                emptyHistory
            } else if let result, result.query.deviceID == query.deviceID,
                      result.query.interval == query.interval, result.query.databaseID == query.databaseID {
                let points = result.samples.compactMap { sample -> HashratePoint? in
                    metric.sensorValue(sample).map { HashratePoint(date: sample.date, value: $0) }
                }
                if let first = points.first, let last = points.last {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    DesktopSensorHistoryMarks(points: points, span: result.span, axisFormat: axisFormat,
                                              height: Double(height), textScale: textScale)
                    #else
                    Chart(points) { point in
                        PointMark(x: .value("Time", point.date), y: .value(metric.title, point.value))
                            .foregroundStyle(FleetTheme.accent)
                            .symbolSize(19)
                            .accessibilityLabel(point.date.formatted(.dateTime.month().day().hour().minute()))
                            .accessibilityValue(metric.label(point.value, spoken: true))
                    }
                    .chartXScale(domain: result.span, range: .plotDimension(startPadding: 4, endPadding: 4))
                    .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) { _ in AxisValueLabel(format: axisFormat) } }
                    .chartYScale(domain: FleetHistoryPresentation.focusedYDomain(for: points.map(\.value)) ?? 0...1)
                    .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
                    .frame(height: height)
                    .accessibilityLabel("Saved \(metric.title.lowercased()) history. \(rangeTitle).")
                    .accessibilityValue("First \(metric.label(first.value, spoken: true)). Latest \(metric.label(last.value, spoken: true)).")
                    .accessibilityIdentifier("detail.sensorHistoryChart")
                    #endif
                    Text("Latest in this range: \(metric.label(last.value))")
                        #if HASHFLEET_DESKTOP_ADAPTER
                        .desktopTextAccessibility(id: "detail.sensorHistoryChart", spokenText:
                            "Saved \(metric.title.lowercased()) history. \(rangeTitle). First \(metric.label(first.value, spoken: true)). Latest \(metric.label(last.value, spoken: true)).")
                        #endif
                        .fleetFont(.caption, weight: .semibold).fleetOverviewInk(FleetTheme.ink)
                    Text("Points average saved readings. Times without readings are blank.")
                        .fleetFont(.caption).fleetOverviewInk(FleetTheme.secondary)
                } else {
                    emptyHistory
                }
            } else {
                #if HASHFLEET_DESKTOP_ADAPTER
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Loading saved readings…").fleetFont(.caption)
                }
                .frame(maxWidth: .infinity, minHeight: Double(height))
                #else
                ProgressView("Loading saved readings…")
                    .frame(maxWidth: .infinity, minHeight: height)
                #endif
            }
        }
        .task(id: query) {
            guard !isDemo, let database else { return }
            let end = Date.now
            let start = end.addingTimeInterval(-interval)
            let samples = await database.getSensorHistory(minerId: deviceID.uuidString, since: start, until: end)
            guard !Task.isCancelled else { return }
            result = Result(query: query, span: start...end, samples: samples)
        }
    }

    private var emptyHistory: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        let layout = DesktopOverviewAxis(stacked: textScale >= FleetTypography.expandedTextScale, rowSpacing: 14, stackSpacing: 10) {
            emptyHistoryContent
        }
        return layout
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .foregroundColor(FleetTheme.ink)
            .fleetCard(padding: 12, fill: FleetTheme.raised, border: FleetTheme.accent.opacity(0.18), cornerRadius: 12)
            .fleetOverviewID("detail.sensorHistoryEmpty")
        #else
        let layout = FleetLayout.isMac && !typeSize.isAccessibilitySize
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 14))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
        return layout { emptyHistoryContent }
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .foregroundStyle(FleetTheme.ink)
            .fleetCard(padding: 12, fill: FleetTheme.raised, border: FleetTheme.accent.opacity(0.18), cornerRadius: 12)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("detail.sensorHistoryEmpty")
        #endif
    }

    @ViewBuilder private var emptyHistoryContent: some View {
            HStack(alignment: .top, spacing: 10) {
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopFleetHistoryGlyph(kind: .trend, tint: FleetTheme.accent, size: 26)
                #else
                Image(systemName: metric == .temperature ? "thermometer.medium" : "bolt")
                    .fleetFont(.headline, weight: .semibold)
                    .foregroundStyle(FleetTheme.accent)
                    .frame(width: 38, height: 38)
                    .background(FleetTheme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                #endif

                VStack(alignment: .leading, spacing: 4) {
                    Text("No saved \(metric.title.lowercased()) readings")
                        .fleetFont(.subheadline, weight: .semibold)
                        #if HASHFLEET_DESKTOP_ADAPTER
                        .desktopSidebarText(id: "detail.sensorHistoryEmpty.title", isHeading: true)
                        #else
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("detail.sensorHistoryEmpty.title")
                        #endif
                    Text(isDemo
                         ? "Sample miners don’t store temperature or power history."
                         : database == nil
                            ? "Saved readings are not available in this workspace."
                            : "Hash Fleet builds this chart from readings saved on this device. Try another time range.")
                        .fleetFont(.caption)
                        .fleetOverviewInk(FleetTheme.secondary)
                        .fleetOverviewID("detail.sensorHistoryEmpty.guidance")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let onViewHashrate {
                #if HASHFLEET_DESKTOP_ADAPTER
                Button("View hashrate trend", action: onViewHashrate)
                    .desktopSidebarControl("View hashrate trend", id: "detail.sensorHistoryEmpty.hashrate")
                    .frame(minHeight: 44)
                #else
                Button("View hashrate trend", systemImage: "chart.xyaxis.line", action: onViewHashrate)
                    .buttonStyle(FleetPrimaryButtonStyle(tone: .secondary, size: .compact,
                                                        fullWidth: !FleetLayout.isMac || typeSize.isAccessibilitySize))
                    .accessibilityIdentifier("detail.sensorHistoryEmpty.hashrate")
                #endif
            }
    }
}

extension FleetHistoryCard {
    func historyChart(
        _ histories: [MinerHistorySeries],
        window: HistoryWindow,
        selection: FleetChartSelection?,
        segments: [FleetHistorySegment]? = nil
    ) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        FleetHistoryChart(
            histories: histories, segments: segments, window: window, recentRange: recentRange,
            isDemo: isDemo, isFleetView: isFleetView, isMinerDetail: isMinerDetail,
            numberFirst: numberFirst, effectiveChartHeight: effectiveChartHeight, rangeTitle: rangeTitle,
            selection: selection, rawSelectedDate: $rawSelectedDate, textScale: desktopTextScale
        )
        #else
        FleetHistoryChart(
            histories: histories, segments: segments, window: window, recentRange: recentRange,
            isDemo: isDemo, isFleetView: isFleetView, isMinerDetail: isMinerDetail,
            numberFirst: numberFirst, effectiveChartHeight: effectiveChartHeight, rangeTitle: rangeTitle,
            selection: selection, rawSelectedDate: $rawSelectedDate,
            numberFirstChartLabelSize: numberFirstChartLabelSize
        )
        #endif
    }
}

#if !HASHFLEET_DESKTOP_ADAPTER
/// Swift Charts and its Audio Graph on Apple. The card's selection and sampled data are shared.
extension FleetHistoryChart {
    private var chartInk: Color { FleetTheme.ink }
    private var chartSecondary: Color { FleetTheme.secondary }
    private var chartAccent: Color { FleetTheme.accent }

    @ViewBuilder
    func nativePlot(_ historyPlot: FleetHistoryPlot) -> some View {
        let displayUnit = historyPlot.displayUnit
        let lastDate = historyPlot.lastDate
        let axisFormat = historyPlot.axisFormat
        let edgeDates = historyPlot.edgeDates

        let nativePlot = Chart {
            historyMarks(historyPlot.series, unit: displayUnit)
            if let selection {
                selectionMarks(selection, unit: displayUnit)
            }
        }
        // Selection is owned by the overlay below. Keeping Swift Charts' built-in x-selection
        // recognizer active at the same time creates two competing state writers on iPad and can
        // trip an internal Charts dictionary assertion while the chart is redrawn.
        .chartXScale(range: .plotDimension(startPadding: FleetChartMarkStyle.xLeadingPadding,
                                           endPadding: FleetChartMarkStyle.xTrailingPadding))
        .chartYScale(domain: historyPlot.yDomain)
        // A focused domain can exclude zero, while AreaMark still draws toward its zero
        // baseline. Contain those marks in the shared plot instead of relying on an iOS
        // page container to clip them. The native Mac pager has no implicit UIKit mask.
        .chartPlotStyle { plot in plot.clipped() }
        .chartForegroundStyleScale(range: FleetChartPalette.colors)
        .chartXAxis {
            if isMinerDetail && !numberFirst {
                AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                    AxisValueLabel(format: axisFormat).foregroundStyle(chartSecondary)
                }
            } else if !numberFirst {
                AxisMarks(values: edgeDates) { value in
                    if let date = value.as(Date.self) {
                        AxisValueLabel(anchor: edgeDates.count == 1 || date == lastDate ? .topTrailing : .topLeading) {
                            Text(date.formatted(axisFormat))
                                .fleetFont(.caption)
                                .monospacedDigit()
                                .foregroundStyle(chartSecondary)
                        }
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: FleetChartMarkStyle.axisGridDash))
                    .foregroundStyle(FleetTheme.separator.opacity(isFleetView ? 0.45 : 0.7))
                AxisValueLabel()
                    .foregroundStyle(chartSecondary)
            }
        }
        .chartLegend(.hidden)
        .frame(height: numberFirst ? nil : effectiveChartHeight)
        .chartOverlay { proxy in
            chartHitOverlay(
                selection: selection,
                proxy: proxy,
                histories: histories,
                window: window
            )
        }
        // Swift Charts may reuse an internal axis/text dictionary after a mark topology or
        // unit transition (for example the first dot becoming a GH/s-to-TH/s line).
        // Rebuild only the plot across those changes; ordinary point updates keep its identity.
        // Selection and page state live on the parent card, not inside the plot.
        .id(historyPlot.scaleIdentity)
        let plot = accessibleChart(nativePlot, historyPlot: historyPlot)

        if numberFirst {
            VStack(spacing: 4) {
                plot.chartXAxis(.hidden)
                    .dynamicTypeSize(numberFirstChartLabelSize)
                    .frame(maxHeight: .infinity)
                previewTimeLabels(
                    leading: edgeDates.count == 2 ? edgeDates[0].formatted(axisFormat) : "",
                    trailing: lastDate?.formatted(axisFormat) ?? ""
                )
                .accessibilityHidden(true) // The plot's descriptor already exposes the sample times.
            }
            .frame(height: effectiveChartHeight)
        } else {
            plot
        }
    }

    private func accessibleChart<Plot: View>(
        _ plot: Plot, historyPlot: FleetHistoryPlot
    ) -> some View {
        // A custom gesture overlay can suppress automatic Charts accessibility. Keep one
        // surface and attach the Audio Graph to that element, not to its ignored children.
        return plot
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenLabel)
            .accessibilityValue(spokenValue(for: historyPlot))
            .accessibilityIdentifier("dashboard.historyChart")
            .accessibilityChartDescriptor(FleetAXChartDescriptorProvider(
                series: historyPlot.plottedHistories, windowHeading: rangeTitle,
                isDemo: isDemo, trendSummary: historyPlot.accessibilityTrend
            ))
    }

    private func previewTimeLabels(leading: String, trailing: String) -> some View {
        // Sample dates change; the endpoints' view identities and their alignment don't.
        // Keep these out of the chart's tick layout and any refresh animation transaction.
        HStack(spacing: 8) {
            Text(leading).frame(maxWidth: .infinity, alignment: .leading)
            Text(trailing).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .fleetFont(.caption)
        .dynamicTypeSize(numberFirstChartLabelSize)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .foregroundStyle(chartSecondary)
        .padding(.leading, 48)  // Clear the y-axis labels.
        .padding(.trailing, 28) // Align near the plot's padded trailing edge.
        .contentTransition(.identity)
        .transaction { transaction in
            transaction.animation = nil
            transaction.disablesAnimations = true
        }
    }

    @ChartContentBuilder
    private func historyMarks(
        _ series: [FleetHistoryChartSeries],
        unit: HashrateUnit
    ) -> some ChartContent {
        ForEach(Array(series.enumerated()), id: \.element.id) { index, item in
            ForEach(item.segments) { segment in
                if segment.points.count == 1, let point = segment.points.first {
                    PointMark(x: .value("Time", point.date), y: .value("Hashrate", unit.value(fromGHs: point.value)))
                        .foregroundStyle(FleetChartPalette.color(for: index))
                        .symbolSize(FleetChartMarkStyle.pointArea)
                } else {
                    segmentMarks(item.history, segment: segment, unit: unit, showsArea: series.count == 1, index: index)
                }
            }
        }
    }

    @ChartContentBuilder
    private func segmentMarks(
        _ history: MinerHistorySeries,
        segment: FleetHistorySegment,
        unit: HashrateUnit,
        showsArea: Bool,
        index: Int
    ) -> some ChartContent {
        // The chart descriptor exposes visible samples; individual mark labels would duplicate them.
        ForEach(segment.points) { point in
            let value = unit.value(fromGHs: point.value)
            let segmentID = "\(history.id.uuidString).\(segment.id)"
            if showsArea {
                AreaMark(
                    x: .value("Time", point.date), y: .value("Hashrate", value),
                    series: .value("Recorded interval", segmentID), stacking: .unstacked
                )
                .foregroundStyle(LinearGradient(
                    colors: [chartInk.opacity(FleetChartMarkStyle.areaTopOpacity), chartInk.opacity(0)],
                    startPoint: .top, endPoint: .bottom
                ))
                .accessibilityHidden(true)
            }
            LineMark(
                x: .value("Time", point.date),
                y: .value("Hashrate", value),
                series: .value("Recorded interval", segmentID)
            )
            .foregroundStyle(FleetChartPalette.color(for: index))
            .lineStyle(StrokeStyle(lineWidth: FleetChartMarkStyle.lineWidth, lineCap: .round, lineJoin: .round,
                                   dash: FleetChartPalette.comparisonDash(for: index)))
            .interpolationMethod(.linear)
        }
    }

    @ChartContentBuilder
    private func selectionMarks(
        _ selection: FleetChartSelection,
        unit: HashrateUnit
    ) -> some ChartContent {
        RuleMark(x: .value("Selected Time", selection.selectedDate))
            .lineStyle(StrokeStyle(lineWidth: FleetChartMarkStyle.selectionRuleWidth, dash: FleetChartMarkStyle.selectionDash))
            .foregroundStyle(chartAccent.opacity(FleetChartMarkStyle.selectionRuleOpacity))
            .accessibilityHidden(true)

        ForEach(selection.seriesValues) { item in
            if let value = item.value {
                let plotValue = unit.value(fromGHs: value)
                PointMark(
                    x: .value("Time", selection.selectedDate),
                    y: .value("Hashrate", plotValue)
                )
                .foregroundStyle(FleetChartPalette.color(for: item.colorIndex))
                .symbolSize(FleetChartMarkStyle.selectionPointArea)
                .accessibilityHidden(true)
            }
        }
    }

    /// Tap overlay to immediately snap and select a point, engaging scrollDisabled on TabView.
    @ViewBuilder
    private func chartHitOverlay(
        selection: FleetChartSelection?,
        proxy: ChartProxy,
        histories: [MinerHistorySeries],
        window: HistoryWindow
    ) -> some View {
        GeometryReader { geometry in
            let hitArea = Rectangle().fill(Color.clear).contentShape(Rectangle())
            if selection != nil {
                // Once selected, own the horizontal drag instead of relying on
                // the chart's scroll-sensitive default recognizer inside TabView.
                hitArea.highPriorityGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            selectChartValue(
                                at: value.location,
                                proxy: proxy,
                                geometry: geometry,
                                histories: histories,
                                window: window
                            )
                        }
                )
            } else {
                // Ordinary swipes continue to page until the user taps a reading.
                // Chart's built-in x-selection recognizer can win the gesture arena on iPad,
                // leaving the overlay without a date to resolve. A high-priority tap keeps the
                // page swipe recognizer available for movement while ensuring a normal tap reaches
                // our snapping path on every supported layout.
                hitArea.highPriorityGesture(
                    SpatialTapGesture().onEnded { value in
                        selectChartValue(
                            at: value.location,
                            proxy: proxy,
                            geometry: geometry,
                            histories: histories,
                            window: window
                        )
                    }
                )
            }
        }
    }

    private func selectChartValue(
        at location: CGPoint,
        proxy: ChartProxy,
        geometry: GeometryProxy,
        histories: [MinerHistorySeries],
        window: HistoryWindow
    ) {
        let plot = proxy.plotFrame.map { geometry[$0] } ??
            CGRect(origin: .zero, size: geometry.size)
        let x = min(max(location.x - plot.minX, 0), plot.width)
        let proxyDate = proxy.value(atX: x, as: Date.self)
        // ChartProxy can return no date, or a date outside the plotted samples, when the
        // chart is embedded in a wide paged layout. Use the actual data range as a bounded
        // fallback so a real tap still reaches the same discrete selection model.
        select(date: proxyDate, fallback: {
            let points = histories.lazy.flatMap(\.points).filter { $0.value.isFinite && $0.value >= 0 }
            guard let first = points.map(\.date).min(), let last = points.map(\.date).max(), plot.width > 0 else { return nil }
            return first.addingTimeInterval(last.timeIntervalSince(first) * Double(x / plot.width))
        })
    }
}
#endif

#if !HASHFLEET_DESKTOP_ADAPTER
struct HistoryPageHeightPreferenceKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
#endif
