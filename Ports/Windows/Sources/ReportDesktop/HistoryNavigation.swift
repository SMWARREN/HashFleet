import Foundation
import ReportCore
import SwiftUI
import UWP
import WinUI

extension MinerDashboard {
    func history(aggregate: Bool, window: String = "15m", metric: TrendMetric = .hashrate) {
        let values: PreviewHistory?
        if let saved {
            if aggregate {
                let members = saved.roster.entries.map { ($0.id, saved.histories[$0.id] ?? SimulatorHistory()) }
                values = SimulatorHistory.fleet(members, window: window, now: Date(), metric: metric)
            } else {
                let history = saved.selection.flatMap { saved.histories[$0.id] } ?? SimulatorHistory()
                values = history.history(window: window, now: Date(), metric: metric)
            }
        } else if snapshot != nil {
            values = simulatorHistory.history(window: window, now: Date(), metric: metric)
        } else {
            values = fleet.history(for: aggregate ? nil : selected, window: window, metric: metric)
        }
        guard let values else { return }
        let scope = aggregate ? (saved == nil ? "Demo fleet" : "My miners") : name
        let count = values.count == 1 ? "1 sample" : "\(values.count) samples"
        start(metric.rawValue + " trend", "\(scope) · \(values.title) · \(count)", route: aggregate ? .history : .miner)
        action("Back to dashboard", "back") { $0.backToDashboard() }
        let controls = StackPanel()
        controls.spacing = 6
        for option in TrendMetric.allCases where option != .temperature || !aggregate {
            controls.children.append(control(option.rawValue, "metric.\(option.rawValue)", primary: option == metric) {
                $0.history(aggregate: aggregate, window: window, metric: option)
            })
        }
        controls.children.append(Divider().native)
        for key in PreviewHistory.windows {
            controls.children.append(control(key, "history.\(key)", primary: key == window) {
                $0.history(aggregate: aggregate, window: key, metric: metric)
            })
        }
        let plot = StackPanel()
        plot.spacing = 10
        if aggregate && saved != nil {
            plot.children.append(Text("Session totals require readings from every saved miner within 30 seconds.")
                .fleetFont(.caption).foregroundStyle(.secondary).native)
        }
        if values.count > 0 {
            if values.count == 1 {
                plot.children.append(Text("One observation, not a trend.").fleetFont(.caption).native)
            } else {
                plot.children.append(Self.bars(values.columns, hourly: false, metric: metric))
            }
            let format = metric.format
            let average = "Average \(format(values.mean))"
            let bounds = "Low \(format(values.minimum)) · High \(format(values.maximum))"
            plot.children.append(Text(average + "\n" + bounds).fleetFont(.subheadline).monospacedDigit().native)
        } else {
            plot.children.append(Text("No readings in this window.").fleetFont(.subheadline).native)
        }
        plot.children.append(Text("Mining activity · 24h").fleetFont(.headline).accessibilityAddTraits(.isHeader).native)
        plot.children.append(Self.bars(values.hours, hourly: true))
        plot.children.append(Text(values.activity).fleetFont(.subheadline).native)
        let missing = values.hours.filter { $0 == nil }.count
        let zero = values.hours.filter { $0 == 0 }.count
        plot.children.append(Text("\(missing) missing (gray) · \(zero) at zero (red) · Oldest first")
            .fleetFont(.caption).foregroundStyle(.secondary).native)
        page.children.append(readingLayout(controls, plot, sidebar: true))
    }

    private static func bars(_ values: [Double?], hourly: Bool, metric: TrendMetric = .hashrate) -> Grid {
        let grid = Grid()
        grid.columnSpacing = 2
        grid.height = hourly ? 28 : 120
        let peak = max(1, values.compactMap { $0 }.max() ?? 1)
        var descriptions: [String] = []
        for (index, reading) in values.enumerated() {
            grid.columnDefinitions.append(ColumnDefinition())
            let cell = Border()
            let color: UWP.Color
            if let reading {
                color = reading == 0 ? UWP.Color(a: 255, r: 181, g: 65, b: 43)
                    : UWP.Color(a: 255, r: 210, g: 132, b: 12)
                cell.height = hourly ? 28 : max(3, 120 * (reading / peak))
            } else {
                color = UWP.Color(a: 255, r: 221, g: 224, b: 230)
                cell.height = hourly ? 28 : 2
            }
            cell.background = SolidColorBrush(color)
            cell.verticalAlignment = .bottom
            Grid.setColumn(cell, Int32(index))
            grid.children.append(cell)
            let value = reading == nil ? "missing" : metric.format(reading)
            descriptions.append("\(index + 1): \(value)")
        }
        AutomationProperties.setAutomationId(grid, hourly ? "activity.hours" : "history.plot")
        let label = hourly ? "Hourly averages, oldest first. " : "Interval averages, oldest first. "
        AutomationProperties.setName(grid, label + descriptions.joined(separator: ", "))
        return grid
    }
}
