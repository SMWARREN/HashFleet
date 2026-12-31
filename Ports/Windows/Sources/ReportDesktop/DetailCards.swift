import ReportCore
import SwiftUI
import UWP
import WinUI

/// Native grouped cards. Numbers lead, and a missing reading is omitted rather than shown as zero.
final class DetailCards {
    weak var owner: MinerDashboard?

    init(_ detail: DetailPresentation, owner: MinerDashboard) {
        self.detail = detail
        self.owner = owner
    }

    let detail: DetailPresentation

    func elements(style: SidebarStyle) -> [FrameworkElement] {
        [conditions(style), trend(style), activity(style), shares(style), pool(style)].compactMap { $0 }
    }

    private func conditions(_ style: SidebarStyle) -> FrameworkElement? {
        guard !detail.conditions.isEmpty else { return nil }
        let box = StackPanel()
        box.spacing = 8
        let heading = style.section("Temperature, power, fans")
        AutomationProperties.setAutomationId(heading, "detail.conditions")
        box.children.append(heading)
        let panel = Grid()
        panel.columnSpacing = 10
        panel.rowSpacing = 8
        let cells = detail.conditions.map { metric($0, style) }
        for cell in cells { panel.children.append(cell) }
        place(panel, cells: cells)
        box.children.append(panel)
        return style.card(box)
    }

    private func metric(_ reading: DetailPresentation.Reading, _ style: SidebarStyle) -> StackPanel {
        let fields = StackPanel()
        fields.spacing = 1
        fields.children.append(style.copyText(reading.title, size: 12, secondary: true))
        let number = style.copyText(reading.number, size: 24, bold: true)
        number.fontFamily = FontFamily("Consolas")
        fields.children.append(number)
        fields.children.append(style.copyText(reading.unit, size: 12, secondary: true))
        AutomationProperties.setName(number, "\(reading.title), \(reading.value)")
        AutomationProperties.setAutomationId(number, "detail.reading." + reading.id)
        return fields
    }

    private func trend(_ style: SidebarStyle) -> FrameworkElement? {
        guard let trend = detail.trend else { return nil }
        let box = StackPanel()
        box.spacing = 6
        let heading = style.section("Hashrate trend")
        AutomationProperties.setAutomationId(heading, "detail.hashrateTrend")
        box.children.append(heading)
        box.children.append(style.copyText(trend.summary, secondary: true))
        if let comparison = trend.comparison {
            box.children.append(style.copyText(comparison, size: 12, secondary: true))
        }
        if trend.count > 1 {
            box.children.append(plot(trend, style))
        } else if trend.count == 1 {
            box.children.append(style.copyText("One observation, not a trend."))
        } else {
            box.children.append(style.copyText("No recorded hashrate in the last 15 minutes."))
        }
        return style.card(box)
    }

    private func plot(_ trend: DetailPresentation.Trend, _ style: SidebarStyle) -> Canvas {
        let graph = Canvas()
        graph.height = 82
        graph.isHitTestVisible = false
        let lines = trend.lines
        _ = graph.sizeChanged.addHandler { [weak graph] _, _ in
            guard let graph, graph.actualWidth > 6 else { return }
            graph.children.clear()
            for line in lines { style.draw(line, in: graph) }
        }
        AutomationProperties.setName(graph, "Low \(trend.low), high \(trend.high)")
        owner?.navigationControls.append(graph)
        return graph
    }

    private func activity(_ style: SidebarStyle) -> FrameworkElement {
        let box = StackPanel()
        box.spacing = 6
        let heading = style.section("Mining activity")
        AutomationProperties.setAutomationId(heading, "detail.activity")
        box.children.append(heading)
        box.children.append(style.copyText(detail.activity))
        if !detail.hours.isEmpty {
            box.children.append(hours(style))
            let missing = detail.hours.filter { $0.average == nil }.count
            let zero = detail.hours.filter { $0.average == 0 }.count
            box.children.append(style.copyText("\(missing) missing · \(zero) at zero · Oldest first", size: 12, secondary: true))
        }
        return style.card(box)
    }

    private func hours(_ style: SidebarStyle) -> Grid {
        let grid = Grid()
        grid.height = 28
        grid.columnSpacing = 2
        for (index, hour) in detail.hours.enumerated() {
            grid.columnDefinitions.append(ColumnDefinition())
            let cell = Border()
            let color: UWP.Color
            if let average = hour.average {
                color = average == 0 ? UWP.Color(a: 255, r: 181, g: 65, b: 43) : UWP.Color(a: 255, r: 210, g: 132, b: 12)
            } else {
                color = UWP.Color(a: 255, r: 221, g: 224, b: 230)
            }
            cell.background = SolidColorBrush(color)
            Grid.setColumn(cell, Int32(index))
            grid.children.append(cell)
        }
        let labels = detail.hours.enumerated().map { "\($0.offset + 1): \($0.element.label)" }
        AutomationProperties.setName(grid, "Hourly averages, oldest first. " + labels.joined(separator: ", "))
        AutomationProperties.setAutomationId(grid, "detail.activity.hours")
        return grid
    }

    private func shares(_ style: SidebarStyle) -> FrameworkElement? {
        guard !detail.shares.isEmpty else { return nil }
        let box = StackPanel()
        box.spacing = 6
        let heading = style.section("Shares")
        AutomationProperties.setAutomationId(heading, "detail.shares")
        box.children.append(heading)
        for row in detail.shares {
            let value = style.copyText(row.value, bold: true)
            value.fontFamily = FontFamily("Consolas")
            let line = style.row(style.copyText(row.title, secondary: true), trailing: value)
            AutomationProperties.setAutomationId(value, "detail.share." + row.id)
            box.children.append(line)
        }
        return style.card(box)
    }

    private func pool(_ style: SidebarStyle) -> FrameworkElement {
        let box = StackPanel()
        box.spacing = 6
        let heading = style.section("Pool status")
        AutomationProperties.setAutomationId(heading, "detail.pool")
        box.children.append(heading)
        box.children.append(style.copyText(detail.pool.title, bold: true))
        let host = style.copyText(detail.pool.host, size: 18, bold: true)
        host.fontFamily = FontFamily("Consolas")
        box.children.append(host)
        if let fallback = detail.pool.usingFallback {
            box.children.append(style.copyText(fallback ? "Fallback pool reported in use." : "Primary pool reported in use.", secondary: true))
        }
        for (title, value) in [("Response", detail.pool.response), ("Difficulty", detail.pool.difficulty),
                               ("Best share", detail.pool.best), ("Session best", detail.pool.session)] {
            let number = style.copyText(value, bold: true)
            number.fontFamily = FontFamily("Consolas")
            box.children.append(style.row(style.copyText(title, secondary: true), trailing: number))
        }
        return style.card(box)
    }

    private func place(_ panel: Grid, cells: [StackPanel]) {
        func arrange(_ panel: Grid) {
            let columns = !DynamicTypeSize().isAccessibilitySize && panel.actualWidth >= 315 && cells.count > 1 ? 2 : 1
            guard panel.columnDefinitions.size != columns else { return }
            panel.columnDefinitions.clear()
            panel.rowDefinitions.clear()
            for _ in 0..<columns { panel.columnDefinitions.append(ColumnDefinition()) }
            for (index, cell) in cells.enumerated() {
                if index.isMultiple(of: columns) {
                    let row = RowDefinition()
                    row.height = .init(value: 1, gridUnitType: .auto)
                    panel.rowDefinitions.append(row)
                }
                Grid.setColumn(cell, Int32(index % columns))
                Grid.setRow(cell, Int32(index / columns))
            }
        }
        arrange(panel)
        _ = panel.sizeChanged.addHandler { [weak panel] _, _ in
            if let panel { arrange(panel) }
        }
        owner?.navigationControls.append(panel)
    }
}
