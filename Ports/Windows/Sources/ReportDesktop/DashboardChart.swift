import Foundation
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    func trendCard(_ trend: DashboardTrend?) -> Border {
        let style = sidebarStyle
        let box = StackPanel()
        box.spacing = 7
        box.children.append(style.section("Hashrate trend"))
        let choices = Grid()
        choices.columnSpacing = 3
        choices.background = style.brush(style.ink, alpha: 10)
        choices.cornerRadius = .init(topLeft: 10, topRight: 10, bottomRight: 10, bottomLeft: 10)
        let large = DynamicTypeSize().isAccessibilitySize
        let columnCount = large ? 2 : 4
        for _ in 0..<columnCount { choices.columnDefinitions.append(ColumnDefinition()) }
        for (index, key) in ["1m", "1h", "5h", "History"].enumerated() {
            let selected = key == dashboardWindow
            let button = control(key + (selected ? ", selected" : ""), "dashboard.range." + key) { owner in
                if key == "History" { return owner.history(aggregate: true, window: owner.dashboardWindow) }
                owner.dashboardWindow = key
                owner.dashboard()
            }
            let text = style.copyText(key + (selected ? " ✓" : ""), bold: selected)
            text.textAlignment = .center
            style.flat(button, content: text, active: selected, height: 30)
            button.minWidth = 0
            button.padding = .init(left: 1, top: 4, right: 1, bottom: 4)
            if index.isMultiple(of: columnCount) {
                let row = RowDefinition()
                row.height = .init(value: 1, gridUnitType: .auto)
                choices.rowDefinitions.append(row)
            }
            Grid.setRow(button, Int32(index / columnCount))
            Grid.setColumn(button, Int32(index % columnCount))
            choices.children.append(button)
        }
        box.children.append(choices)
        if let trend {
            let source = saved == nil ? "Simulated" : "Recorded"
            let summary = style.copyText("\(source) · SHA-256 · \(trend.unit)     ·     \(trend.summary)", size: 12, secondary: true)
            AutomationProperties.setAutomationId(summary, "dashboard.summary")
            box.children.append(summary)
            if trend.count > 1 {
                box.children.append(plot(trend))
            } else {
                box.children.append(style.copyText("One observation, not a trend. Refresh again for another reading."))
            }
        } else {
            let message = saved == nil ? "No samples in this window." : "Refresh each saved miner within 30 seconds to record a fleet total."
            box.children.append(style.copyText(message, secondary: true))
        }
        return style.card(box)
    }

    private func plot(_ trend: DashboardTrend) -> StackPanel {
        let style = sidebarStyle
        let graph = Canvas()
        graph.height = 82
        graph.isHitTestVisible = false
        _ = graph.sizeChanged.addHandler { [weak graph] _, _ in
            guard let graph, graph.actualWidth > 6 else { return }
            graph.children.clear()
            for offset in [0.0, 0.5, 1.0] {
                let y = offset * (graph.height - 6) + 3
                let rule = style.separator()
                rule.width = graph.actualWidth
                Canvas.setTop(rule, y)
                graph.children.append(rule)
            }
            for series in trend.lines {
                style.draw(series, in: graph)
            }
        }
        navigationControls.append(graph)
        let stack = StackPanel()
        stack.spacing = 2
        let ticks = Grid()
        for (value, top) in [(trend.maximum, true), (trend.minimum, false)] {
            let label = style.metric(value, secondary: true)
            label.verticalAlignment = top ? .top : .bottom
            ticks.children.append(label)
        }
        let panel = Grid()
        let scale = ColumnDefinition()
        scale.width = .init(value: 1, gridUnitType: .auto)
        panel.columnDefinitions.append(scale)
        panel.columnDefinitions.append(ColumnDefinition())
        panel.columnSpacing = 10
        Grid.setColumn(graph, 1)
        panel.children.append(ticks)
        panel.children.append(graph)
        stack.children.append(panel)
        let formatter = DateFormatter()
        formatter.timeStyle = .medium
        let start = style.label(formatter.string(from: trend.start), size: 12, secondary: true)
        let end = style.label(formatter.string(from: trend.end), size: 12, secondary: true)
        stack.children.append(style.row(start, trailing: end))
        return stack
    }

    func distribution(_ shares: [DashboardShare]) -> Border {
        let style = sidebarStyle
        let box = StackPanel()
        box.spacing = 8
        box.children.append(style.section("Hashrate by miner"))
        let bar = Grid()
        bar.height = 10
        bar.columnSpacing = 2
        box.children.append(bar)
        for (index, share) in shares.enumerated() {
            let slot = ColumnDefinition()
            slot.width = .init(value: share.fraction, gridUnitType: .star)
            bar.columnDefinitions.append(slot)
            let stripe = Border()
            stripe.background = style.brush(share.rgb)
            stripe.cornerRadius = .init(topLeft: 4, topRight: 4, bottomRight: 4, bottomLeft: 4)
            Grid.setColumn(stripe, Int32(index))
            bar.children.append(stripe)
            let name = style.copyText(share.name, bold: true)
            let value = style.copyText(share.rate + "    ·    " + share.percent, secondary: true)
            if DynamicTypeSize().isAccessibilitySize {
                box.children.append(style.row(name, leading: style.dot(share.rgb)))
                box.children.append(value)
            } else {
                box.children.append(style.row(name, leading: style.dot(share.rgb), trailing: value))
            }
        }
        return style.card(box)
    }
}

private extension SidebarStyle {
    // One path per aligned segment, with no baseline between gaps. An isolated
    // reading is a dot at its own timestamp, never a horizontal extrapolation.
    func draw(_ series: [DashboardTrend.Mark], in graph: Canvas) {
        guard let first = series.first, let last = series.last else { return }
        func x(_ mark: DashboardTrend.Mark) -> Double { 3 + mark.x * (graph.actualWidth - 6) }
        func y(_ mark: DashboardTrend.Mark) -> Double { 3 + mark.y * (graph.height - 6) }
        let tint: UInt32 = dark ? 0xFFB42C : 0xA35B04
        guard series.count > 1 else {
            let marker = dot(tint)
            marker.height = 6
            marker.width = 6
            marker.margin.left = 0
            Canvas.setLeft(marker, x(first) - 3)
            Canvas.setTop(marker, y(first) - 3)
            graph.children.append(marker)
            return
        }
        for fill in [true, false] {
            let figure = PathFigure()
            figure.startPoint = .init(x: Float(x(first)), y: Float(y(first)))
            func connect(_ x: Double, _ y: Double) {
                let edge = LineSegment()
                edge.point = .init(x: Float(x), y: Float(y))
                figure.segments.append(edge)
            }
            for mark in series.dropFirst() { connect(x(mark), y(mark)) }
            if fill {
                connect(x(last), graph.height)
                connect(x(first), graph.height)
                figure.isClosed = true
            }
            let geometry = PathGeometry()
            geometry.figures.append(figure)
            let path = WinUI.Path()
            path.data = geometry
            if fill {
                path.fill = brush(tint, alpha: 23)
            } else {
                path.stroke = brush(tint)
                path.strokeThickness = 2.5
            }
            graph.children.append(path)
        }
    }
}
