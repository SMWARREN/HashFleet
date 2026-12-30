#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation
import HashFleetCore

extension FleetHistoryCard {
    var chartTitle: some View {
        Text("\(showsSavedSensor ? selectedMetric.title : "Hashrate") trend")
            .fleetFont(numberFirst ? .subheadline : (isMinerDetail && !isEssentials ? .caption : .headline), weight: .semibold)
            .fleetOverviewInk(chartInk)
            .fixedSize(horizontal: false, vertical: true)
            #if HASHFLEET_DESKTOP_ADAPTER
            .desktopSidebarText(id: "dashboard.history.title", isHeading: true)
            #else
            .accessibilityAddTraits(.isHeader)
            #endif
    }

    var numberFirstMinerChartHeading: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        HStack(spacing: 8) {
            chartTitle
            Spacer(minLength: 4)
            DesktopFleetHistorySegment(title: "Metric", name: "Metric: \(selectedMetric.title)",
                selected: showsDetailMetrics, identifier: "detail.historyMetric",
                mark: showsDetailMetrics ? .up : .down, individualSurface: true, fillsWidth: false,
                status: showsDetailMetrics ? "Expanded" : "Collapsed") { showsDetailMetrics.toggle() }
        }
        #else
        FleetHorizontalFit {
            HStack(spacing: 8) {
                chartTitle.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 0)
                metricMenu.fixedSize(horizontal: true, vertical: false)
            }
        } fallback: {
            VStack(alignment: .leading, spacing: 0) {
                chartTitle
                metricMenu
            }
        }
        #endif
    }

    var metricMenu: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: dynamicTypeSize.isAccessibilitySize, rowSpacing: 3, stackSpacing: 0) {
            ForEach(MinerHistoryMetric.allCases) { metric in
                DesktopFleetHistorySegment(title: metric.title,
                    name: "History metric: \(metric.title)", selected: metric == selectedMetric,
                    identifier: "detail.historyMetric.\(metric.rawValue)", mark: nil, individualSurface: true, fillsWidth: false
                ) {
                    selectedMetric = metric
                    rawSelectedDate = nil
                    showsDetailMetrics = false
                }
            }
        }
        #else
        Menu {
            ForEach(MinerHistoryMetric.allCases) { metric in
                Button {
                    selectedMetric = metric
                    rawSelectedDate = nil
                } label: {
                    if selectedMetric == metric {
                        Label(metric.title, systemImage: "checkmark")
                    } else {
                        Text(metric.title)
                    }
                }
                .accessibilityAddTraits(selectedMetric == metric ? .isSelected : [])
                .accessibilityIdentifier("detail.historyMetric.\(metric.rawValue)")
            }
        } label: {
            if numberFirst {
                HStack(spacing: 4) {
                    Text("Metric")
                    Image(systemName: "chevron.down").imageScale(.small).accessibilityHidden(true)
                }
                .fleetFont(.caption, weight: .medium)
                .foregroundStyle(chartInk)
                .padding(.horizontal, 10)
                .frame(minHeight: 24)
                .background(FleetTheme.raised, in: Capsule())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            } else {
                Label("Metric: \(selectedMetric.title)", systemImage: "chevron.up.chevron.down")
                    .fleetFont(.subheadline, weight: .medium)
                    .foregroundStyle(chartInk)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 10)
                    .background(FleetTheme.raised, in: RoundedRectangle(cornerRadius: 8))
            }
        }
        .fleetDesignedMenu()
        .accessibilityLabel("History metric")
        .accessibilityValue(selectedMetric.title)
        .accessibilityIdentifier("detail.historyMetric")
        #endif
    }

}
