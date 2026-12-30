import SwiftCrossUI

/// Native paths for the sidebar and Settings motifs. They are not font glyphs, so increasing the OS text
/// size only grows the title, not the artwork or its accessibility tree.
struct DesktopSidebarTileGlyph: Shape {
    let symbol: String

    var isFilled: Bool { symbol == "heart.fill" || symbol == "bolt.fill" }

    func path(in bounds: Path.Rect) -> Path {
        func p(_ x: Double, _ y: Double) -> SIMD2<Double> {
            bounds.origin + .init(x / 12, y / 12) * bounds.size
        }
        func r(_ radius: Double) -> Double { radius * min(bounds.width, bounds.height) / 12 }

        return switch symbol {
        case "network": DesktopOverviewGlyph(kind: .network).path(in: bounds)
        case "waveform.path":
            Path().move(to: p(0.6, 6)).addLine(to: p(3, 6)).addLine(to: p(4.5, 1.5))
                .addLine(to: p(6.5, 10.5)).addLine(to: p(8.5, 4)).addLine(to: p(9.5, 6)).addLine(to: p(11.4, 6))
        case "cpu":
            Path().move(to: p(2.5, 2.5)).addLine(to: p(9.5, 2.5)).addLine(to: p(9.5, 9.5))
                .addLine(to: p(2.5, 9.5)).addLine(to: p(2.5, 2.5))
                .move(to: p(4.5, 1)).addLine(to: p(4.5, 2.5)).move(to: p(7.5, 1)).addLine(to: p(7.5, 2.5))
                .move(to: p(4.5, 9.5)).addLine(to: p(4.5, 11)).move(to: p(7.5, 9.5)).addLine(to: p(7.5, 11))
                .move(to: p(1, 4.5)).addLine(to: p(2.5, 4.5)).move(to: p(1, 7.5)).addLine(to: p(2.5, 7.5))
                .move(to: p(9.5, 4.5)).addLine(to: p(11, 4.5)).move(to: p(9.5, 7.5)).addLine(to: p(11, 7.5))
        case "stethoscope":
            Path().move(to: p(1, 1)).addLine(to: p(1, 3.5)).addQuadCurve(control: p(1, 6), to: p(3.5, 6))
                .addQuadCurve(control: p(6, 6), to: p(6, 3.5)).addLine(to: p(6, 1))
                .move(to: p(3.5, 6)).addLine(to: p(3.5, 8)).addQuadCurve(control: p(3.5, 11), to: p(6.5, 11))
                .addQuadCurve(control: p(9.5, 11), to: p(9.5, 8)).addLine(to: p(9.5, 6))
                .addCircle(center: p(9.5, 4.5), radius: r(1.5))
        case "square.grid.2x2": DesktopOverviewGlyph(kind: .columns).path(in: bounds)
        case "sparkles": DesktopOverviewGlyph(kind: .sparkles).path(in: bounds)
        case "bell.badge", "bell.badge.fill":
            Path().move(to: p(6, 1.5)).addQuadCurve(control: p(2.5, 1.6), to: p(2.5, 5.8))
                .addLine(to: p(1.3, 8.6)).addLine(to: p(10.7, 8.6)).addLine(to: p(9.5, 5.8))
                .move(to: p(4.6, 10)).addQuadCurve(control: p(6, 12), to: p(7.4, 10))
                .addCircle(center: p(9, 2.5), radius: r(1.7))
        case "thermometer.high", "thermometer.medium":
            Path().move(to: p(3.3, 6.8)).addLine(to: p(3.3, 2.4))
                .addQuadCurve(control: p(4.8, 0), to: p(6.3, 2.4)).addLine(to: p(6.3, 6.8))
                .addCircle(center: p(4.8, 8.6), radius: r(2.3))
                .move(to: p(4.8, 8.6)).addLine(to: p(4.8, 4))
                .move(to: p(8.5, 3)).addLine(to: p(10, 3)).move(to: p(8.5, 5.5)).addLine(to: p(10, 5.5))
        case "bolt.trianglebadge.exclamationmark", "bolt.trianglebadge.exclamationmark.fill":
            Path().move(to: p(5.7, 1)).addLine(to: p(1.3, 6.4)).addLine(to: p(4.8, 6.4))
                .addLine(to: p(3.7, 10.9)).addLine(to: p(7.5, 5.1)).addLine(to: p(4.6, 5.1)).addLine(to: p(5.7, 1))
                .move(to: p(9.8, 5.7)).addLine(to: p(9.8, 8.4)).addCircle(center: p(9.8, 10.4), radius: r(0.3))
        case "flask":
            Path().move(to: p(4, 1)).addLine(to: p(8, 1)).move(to: p(5, 1)).addLine(to: p(5, 4.4))
                .addLine(to: p(1.4, 10.5)).addLine(to: p(10.6, 10.5)).addLine(to: p(7, 4.4))
                .addLine(to: p(7, 1)).move(to: p(3.6, 7.2)).addLine(to: p(8.4, 7.2))
        case "slider.horizontal.3": DesktopOverviewGlyph(kind: .controls).path(in: bounds)
        default: detailPath(point: p, radius: r)
        }
    }

    private func detailPath(point p: (Double, Double) -> SIMD2<Double>, radius r: (Double) -> Double) -> Path {
        switch symbol {
        case "gauge.with.needle", "speedometer":
            Path().addCircle(center: p(6, 6), radius: r(5.1))
                .move(to: p(5.1, 6.9)).addLine(to: p(8.5, 3.6))
        case "point.3.connected.trianglepath.dotted":
            Path().move(to: p(3.4, 3.1)).addLine(to: p(8.6, 3.1))
                .move(to: p(3.3, 4.1)).addLine(to: p(5.3, 8.0))
                .move(to: p(8.7, 4.1)).addLine(to: p(6.7, 8.0))
                .addCircle(center: p(2.4, 3.0), radius: r(1.25))
                .addCircle(center: p(9.6, 3.0), radius: r(1.25))
                .addCircle(center: p(6, 9.2), radius: r(1.25))
        case "bolt.fill":
            Path().move(to: p(7.6, 0.6)).addLine(to: p(1.9, 7.0)).addLine(to: p(5.3, 7.0))
                .addLine(to: p(4.4, 11.4)).addLine(to: p(10.1, 5.0)).addLine(to: p(6.7, 5.0))
                .addLine(to: p(7.6, 0.6))
        case "trophy.fill":
            Path().move(to: p(3.0, 1.1)).addLine(to: p(9.0, 1.1)).addLine(to: p(8.8, 4.4))
                .addQuadCurve(control: p(8.6, 7.3), to: p(6, 7.3))
                .addQuadCurve(control: p(3.4, 7.3), to: p(3.2, 4.4)).addLine(to: p(3.0, 1.1))
                .move(to: p(3.0, 2.1)).addLine(to: p(1.0, 2.1))
                .addQuadCurve(control: p(1.1, 5.6), to: p(3.6, 5.7))
                .move(to: p(9.0, 2.1)).addLine(to: p(11.0, 2.1))
                .addQuadCurve(control: p(10.9, 5.6), to: p(8.4, 5.7))
                .move(to: p(6, 7.3)).addLine(to: p(6, 10.5))
                .move(to: p(3.6, 10.7)).addLine(to: p(8.4, 10.7))
        case "doc.text.fill":
            Path().move(to: p(2.5, 1.0)).addLine(to: p(7.6, 1.0)).addLine(to: p(9.5, 3.0))
                .addLine(to: p(9.5, 11.0)).addLine(to: p(2.5, 11.0)).addLine(to: p(2.5, 1.0))
                .move(to: p(7.3, 1.2)).addLine(to: p(7.3, 3.3)).addLine(to: p(9.3, 3.3))
                .move(to: p(4.2, 5.5)).addLine(to: p(7.8, 5.5))
                .move(to: p(4.2, 7.8)).addLine(to: p(7.8, 7.8))
        case "arrow.triangle.2.circlepath":
            Path().move(to: p(1.4, 5.2)).addQuadCurve(control: p(2.5, 0.1), to: p(6.4, 1.5))
                .addQuadCurve(control: p(8.3, 1.7), to: p(9.6, 4.1))
                .move(to: p(6.9, 4.0)).addLine(to: p(9.9, 4.1)).addLine(to: p(10, 1.1))
                .move(to: p(10.6, 6.8)).addQuadCurve(control: p(9.5, 11.9), to: p(5.6, 10.5))
                .addQuadCurve(control: p(3.7, 10.3), to: p(2.4, 7.9))
                .move(to: p(5.1, 8.0)).addLine(to: p(2.1, 7.9)).addLine(to: p(2.0, 10.9))
        case "gearshape.fill":
            Path().addCircle(center: p(6, 6), radius: r(3.7))
                .addCircle(center: p(6, 6), radius: r(1.25))
                .move(to: p(6, 0.9)).addLine(to: p(6, 2.3))
                .move(to: p(9.6, 2.4)).addLine(to: p(8.6, 3.4))
                .move(to: p(11.1, 6)).addLine(to: p(9.7, 6))
                .move(to: p(9.6, 9.6)).addLine(to: p(8.6, 8.6))
                .move(to: p(6, 11.1)).addLine(to: p(6, 9.7))
                .move(to: p(2.4, 9.6)).addLine(to: p(3.4, 8.6))
                .move(to: p(0.9, 6)).addLine(to: p(2.3, 6))
                .move(to: p(2.4, 2.4)).addLine(to: p(3.4, 3.4))
        case "info.circle.fill":
            Path().addCircle(center: p(6, 6), radius: r(5.1))
                .addCircle(center: p(6, 3.5), radius: r(0.3))
                .move(to: p(5.4, 5.7)).addLine(to: p(6, 5.7)).addLine(to: p(6, 8.6))
        case "heart.fill":
            Path().move(to: p(6, 10.8))
                .addCubicCurve(control1: p(3.9, 9.1), control2: p(0.6, 6.4), to: p(0.6, 4.1))
                .addCubicCurve(control1: p(0.6, 1.2), control2: p(4.0, 0.1), to: p(6, 2.8))
                .addCubicCurve(control1: p(8.0, 0.1), control2: p(11.4, 1.2), to: p(11.4, 4.1))
                .addCubicCurve(control1: p(11.4, 6.4), control2: p(8.1, 9.1), to: p(6, 10.8))
        default:
            Path()
        }
    }
}
