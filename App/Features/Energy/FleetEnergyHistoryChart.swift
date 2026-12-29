#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#if os(Windows)
import UWP
import WinUI
#endif

/// Native-backend rendering for the original Energy history data. The Apple target continues to
/// render that same data with Swift Charts in `FleetEnergyHistorySection`.
struct FleetEnergyHistoryChart: View {
    let days: [FleetDailyEnergy]

    private var maximumKWh: Double {
        max(0.1, days.map(\.kWh).filter(\.isFinite).max() ?? 0)
    }

    private var spokenSummary: String {
        "Measured energy per day for the last 7 days. " + days.map { day in
            "\(day.day.formatted(.dateTime.weekday(.wide))): \(FleetEnergyHistorySection.kWh(day.kWh))"
                + (day.isWellCovered ? "" : (day.isToday ? ", so far" : ", partial"))
        }.joined(separator: "; ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(days) { day in
                    dayColumn(day)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 160, alignment: .bottom)
            #if os(Windows)
            .inspect([.onCreate, .afterUpdate]) { (element: WinUI.FrameworkElement) in
                AutomationProperties.setAutomationId(element, "energy.history.chart")
                AutomationProperties.setName(element, spokenSummary)
            }
            #endif
        }
    }

    private func dayColumn(_ day: FleetDailyEnergy) -> some View {
        let fraction = min(1, max(0, day.kWh / maximumKWh))
        let barHeight = max(2, 124 * fraction)
        let opacity = day.isWellCovered ? 1.0 : 0.4
        return VStack(spacing: 4) {
            if !day.isWellCovered && day.coveredMinerMinutes > 0 {
                Text(day.isToday ? "so far" : "partial")
                    .fleetFont(.caption2)
                    .foregroundColor(FleetTheme.secondary)
                    .lineLimit(1)
            } else {
                Text(" ").fleetFont(.caption2)
            }
            Spacer(minLength: 0)
            RoundedRectangle(cornerRadius: 4)
                .fill(FleetSidebarTileTint.yellow.color.opacity(opacity))
                .frame(maxWidth: .infinity)
                .frame(height: barHeight)
            Text(day.day.formatted(.dateTime.weekday(.abbreviated)))
                .fleetFont(.caption2)
                .foregroundColor(FleetTheme.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        #if os(Windows)
        .inspect([.onCreate, .afterUpdate]) { (element: WinUI.FrameworkElement) in
            AutomationProperties.setAccessibilityView(element, .raw)
        }
        #endif
    }
}
#endif
