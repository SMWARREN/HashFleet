#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

extension View {
    func fleetOverviewInk(_ color: Color) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        foregroundColor(color)
        #else
        foregroundStyle(color)
        #endif
    }

    func fleetOverviewID(_ id: String, heading: Bool = false) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        desktopSidebarText(id: id, isHeading: heading)
        #else
        accessibilityIdentifier(id)
            .accessibilityAddTraits(heading ? .isHeader : [])
        #endif
    }
}

/// Map only the symbols used by the shared workspace. Keep the label, reading and action
/// in the screen that owns them. The vector leaf never duplicates their accessible text.
struct FleetOverviewGlyph: View {
    enum Kind: Sendable {
        case sparkles, exit, warning, refreshing, check, network, find, add, more, down, up, controls, sort, columns, split, settings, back

        var symbol: String {
            switch self {
            case .sparkles: "sparkles"
            case .exit: "arrow.up.right"
            case .warning: "exclamationmark.triangle.fill"
            case .refreshing: "arrow.triangle.2.circlepath"
            case .check: "checkmark.circle"
            case .network: "network"
            case .find: "magnifyingglass"
            case .add: "plus.circle"
            case .more: "ellipsis"
            case .down: "chevron.down"
            case .up: "chevron.up"
            case .controls: "slider.horizontal.3"
            case .sort: "arrow.up.arrow.down"
            case .columns: "rectangle.grid.2x2"
            case .split: "sidebar.left"
            case .settings: "gearshape"
            case .back: "chevron.left"
            }
        }
    }

    let kind: Kind
    var tint: Color = FleetTheme.ink
    var size: Double = 14

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewGlyph(kind: kind)
            .stroke(tint, style: .init(width: 1.4, cap: .round, join: .round))
            .frame(width: size, height: size)
            .desktopDecorativeArtwork()
        #else
        Image(systemName: kind.symbol)
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(tint)
            .accessibilityHidden(true)
        #endif
    }
}

#if HASHFLEET_DESKTOP_ADAPTER
/// SwiftCrossUI 0.11 has neither AnyLayout nor a content-bearing SwiftUI menu label.
/// Keep each native button a keyboard target and let the original owner supply its state.
struct DesktopOverviewAxis<Content: View>: View {
    let stacked: Bool
    var rowSpacing: Int = 8
    var stackSpacing: Int = 8
    var rowAlignment: VerticalAlignment = .center
    @ViewBuilder let content: () -> Content

    var body: some View {
        if stacked {
            VStack(alignment: .leading, spacing: stackSpacing) { content() }
        } else {
            HStack(alignment: rowAlignment, spacing: rowSpacing) { content() }
        }
    }
}

/// Vector equivalents of the Mac Solo odds labels. The containing button owns speech.
struct DesktopOddsSymbol: Shape {
    enum Kind { case filter, globe, info }
    let kind: Kind

    func path(in rect: Path.Rect) -> Path {
        func p(_ x: Double, _ y: Double) -> SIMD2<Double> {
            SIMD2(rect.x + x * rect.width / 16, rect.y + y * rect.height / 16)
        }
        let radius = min(rect.width, rect.height) / 16
        switch kind {
        case .filter:
            return Path().move(to: p(1, 4)).addLine(to: p(15, 4))
                .move(to: p(3.5, 8)).addLine(to: p(12.5, 8))
                .move(to: p(6, 12)).addLine(to: p(10, 12))
        case .globe:
            return Path().addCircle(center: p(8, 8), radius: radius * 7)
                .move(to: p(1, 8)).addLine(to: p(15, 8))
                .move(to: p(8, 1)).addQuadCurve(control: p(2, 8), to: p(8, 15))
                .addQuadCurve(control: p(14, 8), to: p(8, 1))
        case .info:
            return Path().addCircle(center: p(8, 8), radius: radius * 7)
                .move(to: p(8, 7.5)).addLine(to: p(8, 11.5))
                .move(to: p(8, 4.5)).addLine(to: p(8, 4.8))
        }
    }
}

struct DesktopOverviewGlyph: Shape {
    let kind: FleetOverviewGlyph.Kind

    private func controlSegments(point p: (Double, Double) -> SIMD2<Double>) -> [(SIMD2<Double>, SIMD2<Double>)] {
        switch kind {
        case .add:
            [(p(2, 8), p(14, 8)), (p(8, 2), p(8, 14))]
        case .controls:
            [(p(2, 4), p(14, 4)), (p(2, 8), p(14, 8)), (p(2, 12), p(14, 12)),
             (p(5, 2), p(5, 6)), (p(10, 6), p(10, 10)), (p(7, 10), p(7, 14))]
        case .sort:
            [(p(5, 14), p(5, 3)), (p(2, 6), p(5, 3)), (p(5, 3), p(8, 6)),
             (p(11, 2), p(11, 13)), (p(8, 10), p(11, 13)), (p(11, 13), p(14, 10))]
        default:
            []
        }
    }

    func path(in rect: Path.Rect) -> Path {
        func p(_ x: Double, _ y: Double) -> SIMD2<Double> {
            SIMD2(rect.x + x * rect.width / 16, rect.y + y * rect.height / 16)
        }
        func lines(_ points: SIMD2<Double>...) -> Path {
            points.dropFirst().reduce(Path().move(to: points[0])) { $0.addLine(to: $1) }
        }
        func segments(_ segments: [(SIMD2<Double>, SIMD2<Double>)]) -> Path {
            segments.reduce(Path()) { $0.move(to: $1.0).addLine(to: $1.1) }
        }
        let radius = min(rect.width, rect.height) / 16
        switch kind {
        case .find: return DesktopSidebarGlyph(kind: .search).path(in: rect)
        case .add, .controls, .sort: return segments(controlSegments(point: p))
        case .down: return DesktopSidebarGlyph(kind: .down).path(in: rect)
        case .up: return DesktopSidebarGlyph(kind: .up).path(in: rect)
        case .back: return lines(p(10, 3), p(5, 8), p(10, 13))
        case .sparkles:
            return lines(p(7, 2), p(8.5, 6.5), p(13, 8), p(8.5, 9.5), p(7, 14),
                         p(5.5, 9.5), p(1, 8), p(5.5, 6.5), p(7, 2))
                .move(to: p(12, 2)).addLine(to: p(15, 2)).move(to: p(13.5, 0.5)).addLine(to: p(13.5, 3.5))
        case .exit:
            return lines(p(3, 13), p(12, 4), p(6, 4)).move(to: p(12, 4)).addLine(to: p(12, 10))
        case .warning:
            return lines(p(8, 2), p(15, 14), p(1, 14), p(8, 2))
                .move(to: p(8, 6)).addLine(to: p(8, 9)).addCircle(center: p(8, 11.5), radius: 0.3 * radius)
        case .refreshing: return DesktopRefreshGlyph().path(in: rect)
        case .check:
            return lines(p(4.5, 8), p(7, 10.5), p(11.5, 5.5)).addCircle(center: p(8, 8), radius: 6.5 * radius)
        case .network:
            return segments([(p(3, 12), p(8, 4)), (p(8, 4), p(13, 12)), (p(13, 12), p(3, 12))])
                .addCircle(center: p(3, 12), radius: 1.4 * radius)
                .addCircle(center: p(8, 4), radius: 1.4 * radius)
                .addCircle(center: p(13, 12), radius: 1.4 * radius)
        case .more:
            return [4.0, 8.0, 12.0].reduce(Path()) { $0.addCircle(center: p($1, 8), radius: radius * 0.65) }
        case .columns:
            return [(1.0, 2.0), (9, 2), (1, 9), (9, 9)].reduce(Path()) { path, tile in
                let (x, y) = tile
                return path.move(to: p(x, y)).addLine(to: p(x + 6, y)).addLine(to: p(x + 6, y + 5))
                    .addLine(to: p(x, y + 5)).addLine(to: p(x, y))
            }
        case .split:
            return lines(p(1, 3), p(15, 3), p(15, 13), p(1, 13), p(1, 3))
                .move(to: p(6, 3)).addLine(to: p(6, 13))
        case .settings:
            return lines(p(6, 2), p(10, 2), p(11, 4), p(13, 4), p(14, 7), p(13, 9),
                         p(13, 11), p(10, 13), p(6, 13), p(3, 11), p(3, 9), p(2, 7),
                         p(3, 4), p(5, 4), p(6, 2))
                .addCircle(center: p(8, 7.5), radius: 2.25 * radius)
        }
    }
}
#endif
