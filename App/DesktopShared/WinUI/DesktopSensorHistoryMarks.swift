#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI

/// Native point and axis rendering for the original saved-temperature/power chart.
/// The screen provides the real samples, range and spoken summary, not synthetic gap values.
struct DesktopSensorHistoryMarks: View {
    let points: [HashratePoint]
    let span: ClosedRange<Date>
    let axisFormat: Date.FormatStyle
    let height: Double
    let textScale: Double

    var body: some View {
        let values = FleetHistoryPresentation.focusedYDomain(for: points.map(\.value)) ?? 0...1
        let domain = DesktopHistoryGeometry.Domain(xStart: span.lowerBound, xEnd: span.upperBound,
                                                  yLower: values.lowerBound, yUpper: values.upperBound)
        let ticks = DesktopHistoryGeometry.valueTicks(in: domain)
        let labelHeight = 15 * max(1, textScale)
        VStack(spacing: 4) {
            GeometryReader { proxy in
                if proxy.size.width.isFinite, proxy.size.height.isFinite {
                    plot(domain: domain, ticks: ticks, size: proxy.size, labelHeight: labelHeight)
                }
            }
            .frame(height: max(1, height - labelHeight - 4))
            HStack(spacing: 10) {
                Text(span.lowerBound.formatted(axisFormat)).desktopDecorativeText()
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Text(span.upperBound.formatted(axisFormat)).desktopDecorativeText()
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .fleetFont(.caption).foregroundColor(FleetTheme.secondary)
        }
    }

    private func plot(domain: DesktopHistoryGeometry.Domain, ticks: [Double], size: ViewSize,
                      labelHeight: Double) -> some View {
        let labelWidth = min(46 * max(1, textScale), size.width / 3)
        let plotWidth = max(0, size.width - labelWidth)
        let plotHeight = size.height
        return HStack(spacing: 0) {
            DesktopPlotLayer(ticks, size: ViewSize(labelWidth, plotHeight)) { value in
                let y = (1 - DesktopHistoryGeometry.normalizedY(value, in: domain)) * plotHeight
                return Text(value.formatted(.number.precision(.fractionLength(0...2))))
                    .desktopDecorativeText().fleetFont(.caption)
                    .foregroundColor(FleetTheme.secondary).lineLimit(1)
                    .frame(width: labelWidth, height: labelHeight, alignment: .leading)
                    .padding(.top, Int(max(0, min(y - labelHeight / 2, plotHeight - labelHeight))))
            }
            ZStack {
                SensorRules(domain: domain, ticks: ticks)
                    .stroke(FleetTheme.separator, style: StrokeStyle(width: 1))
                SensorDots(domain: domain, points: points).fill(FleetTheme.accent)
            }
            .frame(width: plotWidth, height: plotHeight)
            .desktopDecorativeArtwork()
        }
    }
}

private struct SensorRules: Shape {
    let domain: DesktopHistoryGeometry.Domain
    let ticks: [Double]

    func path(in rect: Path.Rect) -> Path {
        ticks.reduce(into: Path()) { path, tick in
            let y = rect.y + (1 - DesktopHistoryGeometry.normalizedY(tick, in: domain)) * rect.height
            path = path.move(to: SIMD2(rect.x, y)).addLine(to: SIMD2(rect.x + rect.width, y))
        }
    }
}

private struct SensorDots: Shape {
    let domain: DesktopHistoryGeometry.Domain
    let points: [HashratePoint]

    func path(in rect: Path.Rect) -> Path {
        let radius = min(sqrt(19 / Double.pi), rect.height / 2, rect.width / 2)
        guard radius > 0 else { return Path() }
        return points.reduce(into: Path()) { path, point in
            let x = rect.x + radius + DesktopHistoryGeometry.normalizedX(point.date, in: domain) * (rect.width - 2 * radius)
            let y = rect.y + radius + (1 - DesktopHistoryGeometry.normalizedY(point.value, in: domain)) * (rect.height - 2 * radius)
            path = path.addCircle(center: SIMD2(x, y), radius: radius)
        }
    }
}
#endif
