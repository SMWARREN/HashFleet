import Foundation
import HashFleetCore

/// Plot inputs for the existing history card. Only the native drawing and input handling differ.
struct FleetHistoryPlot {
    struct ScaleIdentity: Hashable {
        let unit: HashrateUnit
        let segments: [[Bool]]
    }

    let series: [FleetHistoryChartSeries]
    let plottedHistories: [MinerHistorySeries]
    let scaleIdentity: ScaleIdentity
    let yDomain: ClosedRange<Double>
    let lastDate: Date?
    let axisFormat: Date.FormatStyle
    let edgeDates: [Date]

    var displayUnit: HashrateUnit { scaleIdentity.unit }

    init(
        histories: [MinerHistorySeries], segments: [FleetHistorySegment]? = nil,
        window: HistoryWindow, recentRange: FleetRecentRange, isMinerDetail: Bool,
        usesLargeAxisLabels: Bool
    ) {
        let pointBudget = isMinerDetail
            ? FleetHistoryPresentation.detailChartPointBudget
            : FleetHistoryPresentation.dashboardChartPointBudget
        let series = histories.map { history in
            FleetHistoryChartSeries(history: history, segments: segments, maximumCount: pointBudget)
        }
        let plottedHistories = series.map(\.history)
        let maxGHs = histories.lazy.flatMap(\.points).map(\.value)
            .filter { $0.isFinite && $0 >= 0 }
            .max() ?? 0
        let displayUnit = FleetFormat.hashrateDisplayUnit(forGHs: maxGHs)
        let plottedPoints = plottedHistories.flatMap(\.points)
        let dates = plottedPoints.map(\.date)
        let firstDate = dates.min()
        let lastDate = dates.max()
        let axisFormat = window.axisFormat(recentRange: recentRange)
        let edgeDates: [Date] = if let firstDate, let lastDate, firstDate != lastDate,
            firstDate.formatted(axisFormat) != lastDate.formatted(axisFormat), !usesLargeAxisLabels {
            [firstDate, lastDate]
        } else {
            lastDate.map { [$0] } ?? []
        }

        self.series = series
        self.plottedHistories = plottedHistories
        self.scaleIdentity = ScaleIdentity(unit: displayUnit, segments: series.map { series in
            series.segments.map { $0.points.count == 1 }
        })
        self.yDomain = FleetHistoryPresentation.focusedYDomain(
            for: plottedPoints.map { displayUnit.value(fromGHs: $0.value) }
        ) ?? 0...1
        self.lastDate = lastDate
        self.axisFormat = axisFormat
        self.edgeDates = edgeDates
    }

    var accessibilityTrend: String {
        guard plottedHistories.count == 1, let points = plottedHistories.first?.points, let first = points.first else {
            return "Comparing \(plottedHistories.count) miners. Each series is identified in the legend."
        }
        let startValue = FleetFormat.hashrateWithUnit(first.value)
        guard let last = points.last, points.count > 1 else {
            return "One reading, \(startValue). More readings are needed for a trend."
        }
        let endValue = FleetFormat.hashrateWithUnit(last.value)
        if startValue == endValue { return "First and latest readings: \(endValue)." }
        return "First reading: \(startValue). Latest reading: \(endValue)."
    }
}
