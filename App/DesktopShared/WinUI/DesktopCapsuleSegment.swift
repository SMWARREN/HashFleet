import SwiftCrossUI

/// Rounds only the exterior ends of a segmented track when clipShape is unavailable.
struct DesktopCapsuleSegment: Shape {
    let roundLeading: Bool
    let roundTrailing: Bool

    func path(in bounds: Path.Rect) -> Path {
        let left = bounds.x
        let right = left + bounds.width
        let top = bounds.y
        let bottom = top + bounds.height
        let radius = bounds.height / 2
        let center = top + radius
        let halfWidth = bounds.width / (roundLeading && roundTrailing ? 2 : 1)
        let leading = roundLeading ? min(radius, halfWidth) : 0
        let trailing = roundTrailing ? min(radius, halfWidth) : 0
        let tangent = 0.5522847498
        var path = Path().move(to: SIMD2(left + leading, top)).addLine(to: SIMD2(right - trailing, top))
        if roundTrailing {
            path = path.addCubicCurve(control1: SIMD2(right - trailing * (1 - tangent), top),
                                      control2: SIMD2(right, center - radius * tangent), to: SIMD2(right, center))
                .addCubicCurve(control1: SIMD2(right, center + radius * tangent),
                               control2: SIMD2(right - trailing * (1 - tangent), bottom), to: SIMD2(right - trailing, bottom))
        } else {
            path = path.addLine(to: SIMD2(right, bottom))
        }
        path = path.addLine(to: SIMD2(left + leading, bottom))
        if roundLeading {
            return path.addCubicCurve(control1: SIMD2(left + leading * (1 - tangent), bottom),
                                      control2: SIMD2(left, center + radius * tangent), to: SIMD2(left, center))
                .addCubicCurve(control1: SIMD2(left, center - radius * tangent),
                               control2: SIMD2(left + leading * (1 - tangent), top), to: SIMD2(left + leading, top))
        }
        return path.addLine(to: SIMD2(left, top))
    }
}
