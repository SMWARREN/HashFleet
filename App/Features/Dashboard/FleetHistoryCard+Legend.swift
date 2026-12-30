#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
import Charts
#endif
import Foundation
import HashFleetCore

/// Legend item representation for rendering both unselected and selected chart states.
struct FleetChartLegendItem: Identifiable, Sendable {
    let id: UUID
    let name: String
    let color: Color
    let seriesValue: FleetChartSelection.SeriesValue?
    var dash: [CGFloat] = []

    var formattedRate: String { seriesValue?.formattedRate ?? "" }
    var isMissing: Bool { seriesValue?.isMissing ?? false }
    var accessibleDescription: String { seriesValue?.accessibilityText ?? name }
}

/// Miner legend row grid shown below the history chart.
extension FleetHistoryCard {
    func historyLegend(
        for histories: [MinerHistorySeries],
        selection: FleetChartSelection?
    ) -> some View {
        let items: [FleetChartLegendItem] = histories.enumerated().map { index, history in
            let historyValue = selection?.seriesValues.first(where: { $0.id == history.id })
            return FleetChartLegendItem(
                id: history.id,
                name: history.name,
                color: FleetChartPalette.color(for: index),
                seriesValue: historyValue,
                dash: FleetChartPalette.comparisonDash(for: index)
            )
        }

        #if HASHFLEET_DESKTOP_ADAPTER
        return DesktopAdaptiveGrid(items, minimumWidth: selection == nil ? 140 : 240,
                                   columnSpacing: 8, rowSpacing: 8) { item in
            if selection != nil {
                legendItemView(item).padding(.horizontal, 8).padding(.vertical, 6)
                    .background { RoundedRectangle(cornerRadius: 8).fill(FleetTheme.raised) }
            } else {
                legendItemView(item)
            }
        }
        .padding(.top, 4)
        .desktopSidebarText(id: "dashboard.historyLegend")
        #else
        return Group {
            if selection != nil {
                let columns = [GridItem(dynamicTypeSize.isAccessibilitySize ? .flexible() : .adaptive(minimum: 240),
                                        spacing: 8, alignment: .leading)]
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(items) { item in
                        legendItemView(item)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), alignment: .leading)], spacing: 8) {
                    ForEach(items) { item in legendItemView(item) }
                }
            }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard.historyLegend")
        #endif
    }

    private func legendItemView(_ item: FleetChartLegendItem) -> some View {
        HStack(spacing: 6) {
            #if HASHFLEET_DESKTOP_ADAPTER
            DesktopFleetHistoryLegendLine(dash: item.dash.map(Double.init))
                .stroke(item.color, style: .init(width: 2))
                .frame(width: 25, height: 2)
                .desktopDecorativeArtwork()
            #else
            Rectangle()
                .frame(width: 25, height: 2)
                .hidden()
                .overlay {
                    Path { path in
                        path.move(to: CGPoint(x: 0, y: 1))
                        path.addLine(to: CGPoint(x: 25, y: 1))
                    }
                    .stroke(item.color, style: StrokeStyle(lineWidth: 2, dash: item.dash))
                }
                .accessibilityHidden(true)
            #endif

            Text(item.name)
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopTextAccessibility(id: "dashboard.historyLegend.item.\(item.id.uuidString)",
                                          spokenText: item.accessibleDescription)
                #endif
                .fleetFont(.caption)
                .fleetOverviewInk(FleetTheme.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            if let seriesValue = item.seriesValue {
                Text(seriesValue.isMissing ? "No reading" : seriesValue.formattedRate)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .desktopDecorativeText()
                    #endif
                    .fleetFont(.caption, weight: .semibold, design: .monospaced)
                    .fleetOverviewInk(seriesValue.isMissing ? FleetTheme.secondary : FleetTheme.ink)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    #if !HASHFLEET_DESKTOP_ADAPTER
                    .accessibilityIdentifier("dashboard.historySelection.series.\(item.id.uuidString)")
                    #endif
            }
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .combine)
        .accessibilityLabel(item.accessibleDescription)
        .accessibilityIdentifier("dashboard.historyLegend.item.\(item.id.uuidString)")
        #endif
    }
}
