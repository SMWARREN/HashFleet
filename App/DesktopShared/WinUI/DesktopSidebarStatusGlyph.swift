import SwiftCrossUI

/// Small, font-independent equivalents of the two production SF status symbols.
/// The adjacent native text carries the spoken label, not the path.
struct DesktopSidebarStatusGlyph: Shape {
    let isOffline: Bool

    func path(in bounds: Path.Rect) -> Path {
        func p(_ x: Double, _ y: Double) -> SIMD2<Double> {
            SIMD2(bounds.x + x * bounds.width / 10, bounds.y + y * bounds.height / 10)
        }
        if isOffline {
            // Interrupted Wi-Fi arcs and a diagonal stroke, in a single fill path.
            return Path().move(to: p(1.1, 2.9))
                .addQuadCurve(control: p(5, 0), to: p(9, 2.9))
                .addLine(to: p(8.1, 4)).addQuadCurve(control: p(5, 1.8), to: p(2, 4)).addLine(to: p(1.1, 2.9))
                .move(to: p(2.7, 5)).addQuadCurve(control: p(5, 3.1), to: p(7.3, 5))
                .addLine(to: p(6.3, 6.1)).addQuadCurve(control: p(5, 5.1), to: p(3.7, 6.1)).addLine(to: p(2.7, 5))
                .addCircle(center: p(5, 7.6), radius: bounds.width / 12)
                .move(to: p(0.3, 1)).addLine(to: p(1.1, 0.3))
                .addLine(to: p(9.7, 9)).addLine(to: p(8.9, 9.7)).addLine(to: p(0.3, 1))
        }
        return Path().move(to: p(5.7, 0.3))
            .addCubicCurve(control1: p(5.7, 2.4), control2: p(8.4, 3.1), to: p(8.6, 5.8))
            .addCubicCurve(control1: p(9.1, 8.5), control2: p(7.1, 9.8), to: p(5, 9.8))
            .addCubicCurve(control1: p(0.9, 9.8), control2: p(0.5, 6.3), to: p(2.7, 3.7))
            .addQuadCurve(control: p(2.7, 5), to: p(3.7, 5.4))
            .addQuadCurve(control: p(3.3, 2.4), to: p(5.7, 0.3))
    }
}
