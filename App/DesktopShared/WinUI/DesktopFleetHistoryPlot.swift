import Foundation
import HashFleetCore
@_spi(Backends) import SwiftCrossUI
#if os(Windows)
import UWP
import WinUI
import WinUIBackend
#elseif os(macOS)
import AppKit
import AppKitBackend
#endif

/// Native drawing and input for the original chart. This leaf owns no time range or selection state.
struct DesktopFleetHistoryPlot: View {
    let chart: FleetHistoryChart
    private let projection: DesktopHistoryGeometry.Projection
    private let dates: [Date]
    private let spokenValue: String

    init(chart: FleetHistoryChart, plot: FleetHistoryPlot) {
        self.chart = chart
        self.projection = DesktopHistoryGeometry.project(plot)
        self.dates = Set(plot.plottedHistories.flatMap(\.points).filter {
            $0.value.isFinite && $0.value >= 0
        }.map(\.date)).sorted()
        self.spokenValue = chart.spokenValue(for: plot)
    }

    var body: some View {
        if let domain = projection.domain {
            let labelHeight = max(14, 14 * chart.textScale)
            VStack(spacing: 4) {
                GeometryReader { proxy in
                    let ticks = DesktopHistoryGeometry.valueTicks(in: domain)
                    let size = proxy.size
                    let labelWidth = min(34 * chart.textScale, size.width / 3)
                    let plotSize = ViewSize(max(0, size.width - labelWidth), size.height)
                    HStack(alignment: .top, spacing: 0) {
                        valueLabels(ticks, domain: domain, width: labelWidth, height: size.height,
                                    labelHeight: labelHeight)
                        ZStack(alignment: .topLeading) {
                            plotContent(ticks, domain: domain, size: plotSize)
                            DesktopHistoryPlotInput(
                                label: chart.spokenLabel, value: spokenValue, date: chart.selection?.selectedDate,
                                dates: dates, domain: domain, select: { chart.select(date: $0) },
                                clear: { chart.rawSelectedDate = nil }
                            )
                        }
                        .frame(width: plotSize.width, height: plotSize.height)
                    }
                }
                .frame(height: max(1, Double(chart.effectiveChartHeight) - labelHeight - 4))
                timeLabels
            }
        }
    }

    private var timeLabels: some View {
        HStack(spacing: 8) {
            Text(projection.edgeTicks.first(where: { !$0.anchorTrailing })?.label ?? "")
                .desktopDecorativeText()
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(projection.edgeTicks.last?.label ?? "")
                .desktopDecorativeText()
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.leading, Int(48 * chart.textScale))
        .padding(.trailing, 28)
        .fleetFont(.caption, design: .monospaced)
        .foregroundColor(FleetTheme.secondary)
    }

    private func valueLabels(_ ticks: [Double], domain: DesktopHistoryGeometry.Domain,
                             width: Double, height: Double, labelHeight: Double) -> some View {
        let step = ticks.count > 1 ? ticks[1] - ticks[0] : 1
        let precision = Int(min(8, max(0, ceil(-log10(max(step, 1e-8))))))
        return DesktopPlotLayer(ticks, size: ViewSize(width, height)) { value in
            let y = (1 - DesktopHistoryGeometry.normalizedY(value, in: domain)) * height
            Text(value.formatted(.number.precision(.fractionLength(precision))))
                .desktopDecorativeText()
                .lineLimit(1)
                .frame(width: width, height: labelHeight, alignment: .leading)
                .padding(.top, Int(max(0, min(y - labelHeight / 2, height - labelHeight))))
        }
        .fleetFont(.caption)
        .foregroundColor(FleetTheme.secondary)
    }

    private func pixel(_ x: Double, _ y: Double, in size: ViewSize) -> SIMD2<Double> {
        let scale = DesktopHistoryGeometry.HorizontalScale(width: size.width)
        return SIMD2(scale.position(for: x), (1 - y) * size.height)
    }

    @ViewBuilder
    private func plotContent(_ ticks: [Double], domain: DesktopHistoryGeometry.Domain, size: ViewSize) -> some View {
        let lines = ticks.map { value in
            let y = (1 - DesktopHistoryGeometry.normalizedY(value, in: domain)) * size.height
            return [SIMD2(0, y), SIMD2(size.width, y)]
        }.flatMap { DesktopHistoryGeometry.dashedRuns($0, pattern: FleetChartMarkStyle.axisGridDash.map { Double($0) }) }
        ZStack(alignment: .topLeading) {
            PolylinesShape(polylines: lines)
                .stroke(FleetTheme.separator.opacity(chart.isFleetView ? 0.45 : 0.7), style: StrokeStyle(width: 1))
                .frame(width: size.width, height: size.height)
            if projection.series.count == 1, let series = projection.series.first {
                DesktopPlotLayer(series.segments.filter { !$0.isDot }, size: size) { segment in
                    area(AreaShape(polygon: areaPolygon(segment, domain: domain, size: size)), size: size)
                }
            }
            DesktopPlotLayer(projection.series.flatMap(\.segments), size: size) { segment in
                let color = FleetChartPalette.color(for: segment.seriesIndex)
                if segment.isDot, let point = segment.points.first {
                    DotShape(center: pixel(point.x, point.y, in: size), area: FleetChartMarkStyle.pointArea)
                        .fill(color)
                        .frame(width: size.width, height: size.height)
                } else {
                    let pattern = FleetChartPalette.comparisonDash(for: segment.seriesIndex).map { Double($0) }
                    let points = segment.points.map { pixel($0.x, $0.y, in: size) }
                    let runs = DesktopHistoryGeometry.dashedRuns(points, pattern: pattern)
                    PolylinesShape(polylines: runs)
                        .stroke(color, style: StrokeStyle(width: Double(FleetChartMarkStyle.lineWidth),
                                                         cap: .round, join: .round))
                        .frame(width: size.width, height: size.height)
                }
            }
            if let selection = chart.selection,
               selection.selectedDate >= domain.xStart, selection.selectedDate <= domain.xEnd {
                selectionLayer(selection, domain: domain, size: size)
            }
        }
        #if os(Windows)
        .inspect(.afterUpdate) { canvas in
            canvas.isHitTestVisible = false
            canvas.clipToSplitBounds(width: size.vector.x, height: size.vector.y)
            AutomationProperties.setAccessibilityView(canvas, .raw)
        }
        #endif
    }

    @ViewBuilder
    private func selectionLayer(_ selection: FleetChartSelection, domain: DesktopHistoryGeometry.Domain,
                                size: ViewSize) -> some View {
        let x = DesktopHistoryGeometry.normalizedX(selection.selectedDate, in: domain)
        let runs = DesktopHistoryGeometry.dashedRuns([pixel(x, 1, in: size), pixel(x, 0, in: size)],
                                                     pattern: FleetChartMarkStyle.selectionDash.map { Double($0) })
        PolylinesShape(polylines: runs)
            .stroke(FleetTheme.accent.opacity(FleetChartMarkStyle.selectionRuleOpacity),
                    style: StrokeStyle(width: Double(FleetChartMarkStyle.selectionRuleWidth)))
            .frame(width: size.width, height: size.height)
        DesktopPlotLayer(selection.seriesValues, size: size) { item in
            if let value = item.value, value.isFinite, value >= 0 {
                let y = DesktopHistoryGeometry.normalizedY(projection.displayUnit.value(fromGHs: value), in: domain)
                if (0...1).contains(y) {
                    DotShape(center: pixel(x, y, in: size), area: FleetChartMarkStyle.selectionPointArea)
                        .fill(FleetChartPalette.color(for: item.colorIndex))
                        .frame(width: size.width, height: size.height)
                }
            }
        }
    }

    private func areaPolygon(_ segment: DesktopHistoryGeometry.ProjectedSegment,
                             domain: DesktopHistoryGeometry.Domain, size: ViewSize) -> [SIMD2<Double>] {
        guard let first = segment.points.first, let last = segment.points.last else { return [] }
        let y = max(0, DesktopHistoryGeometry.normalizedY(0, in: domain))
        return segment.points.map { pixel($0.x, $0.y, in: size) }
            + [pixel(last.x, y, in: size), pixel(first.x, y, in: size)]
    }

    @ViewBuilder
    private func area(_ shape: AreaShape, size: ViewSize) -> some View {
        #if os(Windows)
        // Paths accept a gradient brush even though SwiftCrossUI's Shape.fill only accepts Color.
        shape.fill(FleetTheme.ink.opacity(FleetChartMarkStyle.areaTopOpacity))
            .inspect(.afterUpdate) { (widget: WinUI.Path) in
                guard let ink = (widget.fill as? WinUI.SolidColorBrush)?.color else { return }
                let start = WinUI.GradientStop()
                start.color = ink
                start.offset = 0
                let end = WinUI.GradientStop()
                end.color = UWP.Color(a: 0, r: ink.r, g: ink.g, b: ink.b)
                end.offset = 1
                let collection = WinUI.GradientStopCollection()
                collection.append(start)
                collection.append(end)
                let brush = WinUI.LinearGradientBrush()
                brush.mappingMode = .absolute
                brush.startPoint = .init(x: 0, y: 0)
                brush.endPoint = .init(x: 0, y: Float(size.height))
                brush.gradientStops = collection
                widget.fill = brush
            }
            .frame(width: size.width, height: size.height)
        #else
        // The AppKit compatibility harness uses a translucent fill. The shipping Mac app keeps Charts.
        shape.fill(FleetTheme.ink.opacity(FleetChartMarkStyle.areaTopOpacity))
            .frame(width: size.width, height: size.height)
        #endif
    }
}

/// Only for stateless decorations. The pinned ForEach retains its child builders across
/// layout probes, so a GeometryReader can leave them using a zero or stale viewport.
/// Measure the overlay independently and build its children only at the committed size.
struct DesktopPlotLayer<Content: View>: View {
    let size: ViewSize
    let content: () -> [Content]
    let body = EmptyView()

    init<Data: Sequence>(_ data: Data, size: ViewSize, @ViewBuilder makeChild: @escaping (Data.Element) -> Content) {
        self.size = size
        content = { data.map(makeChild) }
    }

    func children<Backend: BaseAppBackend>(backend: Backend, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?,
                                           environment: EnvironmentValues) -> any ViewGraphNodeChildren {
        DesktopPlotLayerChildren<Content>()
    }

    func asWidget<Backend: BaseAppBackend>(_ children: any ViewGraphNodeChildren, backend: Backend) -> Backend.Widget {
        backend.createContainer()
    }

    func computeLayout<Backend: BaseAppBackend>(_ widget: Backend.Widget, children: any ViewGraphNodeChildren,
                                                proposedSize: ProposedViewSize, environment: EnvironmentValues,
                                                backend: Backend) -> ViewLayoutResult {
        .leafView(size: size)
    }

    func commit<Backend: BaseAppBackend>(_ widget: Backend.Widget, children: any ViewGraphNodeChildren,
                                         layout: ViewLayoutResult, environment: EnvironmentValues, backend: Backend) {
        let storage = children.requiring(DesktopPlotLayerChildren<Content>.self)
        let views = content()
        while storage.nodes.count > views.count {
            backend.remove(childAt: storage.nodes.count - 1, from: widget)
            storage.nodes.removeLast()
        }
        for (index, view) in views.enumerated() {
            if index == storage.nodes.count {
                let node = AnyViewGraphNode(for: view, backend: backend, environment: environment)
                storage.nodes.append(node)
                backend.insert(node.widget.into(), into: widget, at: index)
            }
            let node = storage.nodes[index]
            _ = node.computeLayout(with: view, proposedSize: ProposedViewSize(layout.size), environment: environment)
            _ = node.commit()
            backend.setPosition(ofChildAt: index, in: widget, to: .zero)
        }
        backend.setSize(of: widget, to: layout.size.vector)
    }
}

@MainActor
private final class DesktopPlotLayerChildren<Content: View>: ViewGraphNodeChildren {
    var nodes: [AnyViewGraphNode<Content>] = []
    var widgets: [AnyWidget] { nodes.map(\.widget) }
    var erasedNodes: [ErasedViewGraphNode] { nodes.map(ErasedViewGraphNode.init(wrapping:)) }
}

private typealias PlotPath = SwiftCrossUI.Path

private struct PolylinesShape: SwiftCrossUI.Shape {
    let polylines: [[SIMD2<Double>]]

    func path(in bounds: PlotPath.Rect) -> PlotPath {
        var path = PlotPath()
        for line in polylines where line.count >= 2 {
            path = path.move(to: line[0])
            for point in line.dropFirst() { path = path.addLine(to: point) }
        }
        return path
    }
}

private struct DotShape: SwiftCrossUI.Shape {
    let center: SIMD2<Double>
    let area: CGFloat

    func path(in bounds: PlotPath.Rect) -> PlotPath {
        PlotPath().addCircle(center: center, radius: (Double(area) / .pi).squareRoot())
    }
}

private struct AreaShape: SwiftCrossUI.Shape {
    let polygon: [SIMD2<Double>]

    func path(in bounds: PlotPath.Rect) -> PlotPath {
        guard let first = polygon.first else { return PlotPath() }
        let path = polygon.dropFirst().reduce(PlotPath().move(to: first)) { $0.addLine(to: $1) }
        return path.addLine(to: first)
    }
}
