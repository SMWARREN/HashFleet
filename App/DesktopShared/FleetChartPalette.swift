import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

/// The same colors and line patterns identify each series in the plot and its legend.
enum FleetChartPalette {
    static let colors: [Color] = [FleetTheme.accent, FleetTheme.positive, FleetTheme.chartThird, FleetTheme.chartFourth]
    private static let comparisonDashes: [[CGFloat]] = [[], [7, 4], [2, 4], [9, 3, 2, 3], [13, 4], [4, 2, 1, 2]]

    static func color(for index: Int) -> Color {
        colors[index % colors.count]
    }

    static func comparisonDash(for index: Int) -> [CGFloat] {
        comparisonDashes[index % comparisonDashes.count]
    }
}

enum FleetChartMarkStyle {
    static let xLeadingPadding: CGFloat = 16
    static let xTrailingPadding: CGFloat = 24
    static let lineWidth: CGFloat = 2.5
    static let pointArea: CGFloat = 30
    static let selectionPointArea: CGFloat = 45
    static let selectionRuleWidth: CGFloat = 1.5
    static let selectionDash: [CGFloat] = [4, 4]
    static let selectionRuleOpacity = 0.65
    static let areaTopOpacity = 0.10
    static let axisGridDash: [CGFloat] = [3, 4]
}
