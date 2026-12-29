#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

/// The plot inside the original history card. The card owns the active range and selected date;
/// the native chart receives the same samples and writes back through the same binding.
struct FleetHistoryChart: View {
    let histories: [MinerHistorySeries]
    let segments: [FleetHistorySegment]?
    let window: HistoryWindow
    let recentRange: FleetRecentRange
    let isDemo: Bool
    let isFleetView: Bool
    let isMinerDetail: Bool
    let numberFirst: Bool
    let effectiveChartHeight: CGFloat
    let rangeTitle: String
    let selection: FleetChartSelection?
    @Binding var rawSelectedDate: Date?
    #if HASHFLEET_DESKTOP_ADAPTER
    var textScale = 1.0
    private var usesLargeAxisLabels: Bool { textScale >= 1.5 }
    #else
    let numberFirstChartLabelSize: DynamicTypeSize
    private var usesLargeAxisLabels: Bool { numberFirstChartLabelSize.isAccessibilitySize }
    #endif

    var body: some View {
        let plot = FleetHistoryPlot(
            histories: histories, segments: segments, window: window, recentRange: recentRange,
            isMinerDetail: isMinerDetail, usesLargeAxisLabels: usesLargeAxisLabels
        )
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopFleetHistoryPlot(chart: self, plot: plot)
        #else
        nativePlot(plot)
        #endif
    }

    var spokenLabel: String {
        let source = isDemo ? "Simulated" : "Recorded"
        return isFleetView ? "\(source) fleet hashrate history" : "\(source) hashrate history by miner"
    }

    func spokenValue(for plot: FleetHistoryPlot) -> String {
        "\(rangeTitle). \(selection?.accessibleSummary ?? plot.accessibilityTrend)"
    }

    func select(date: Date?, fallback: () -> Date? = { nil }) {
        if let date, FleetChartSelection.nearestValidDate(
            to: date, in: histories, tolerance: window.selectionTolerance
        ) != nil {
            rawSelectedDate = date
        } else if let fallback = fallback(), let snapped = FleetChartSelection.nearestValidDate(
            to: fallback, in: histories, tolerance: window.selectionTolerance
        ) {
            rawSelectedDate = snapped
        }
    }
}
