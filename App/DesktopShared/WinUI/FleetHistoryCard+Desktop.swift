#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI

/// Translate Windows text scale to the original history card's layout breakpoints.
struct DesktopFleetHistoryCardTypeSize: Comparable {
    let scale: Double
    static let xLarge = Self(scale: 1.15)
    var isAccessibilitySize: Bool { scale >= FleetTypography.expandedTextScale }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.scale < rhs.scale }
}

struct DesktopFleetHistorySegment: View {
    let title: String
    let name: String
    let selected: Bool
    let identifier: String
    let mark: DesktopSidebarGlyph.Kind?
    let individualSurface: Bool
    var fillsWidth: Bool = true
    var status: String? = nil
    let action: @MainActor @Sendable () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                    .fleetFont(.caption, weight: selected ? .semibold : .medium)
                    .foregroundColor(selected ? FleetTheme.ink : FleetTheme.secondary)
                if let mark {
                    DesktopSidebarGlyph(kind: mark)
                        .stroke(FleetTheme.ink, style: .init(width: 1.3, cap: .round, join: .round))
                        .frame(width: 10, height: 10)
                        .desktopDecorativeArtwork()
                }
            }
            .padding(.horizontal, 5)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 24)
            .background {
                if individualSurface || selected {
                    Capsule().fill(selected ? FleetTheme.ink.opacity(0.13) : FleetTheme.raised).padding(2)
                }
            }
            .frame(minWidth: 44, minHeight: 44)
        }
        .desktopSidebarControl(name, id: identifier, status: status ?? (selected ? "Selected" : ""))
        .buttonStyle(.plain)
    }
}

struct DesktopFleetHistoryGlyph: View {
    enum Kind: Sendable { case trend, stack, selection, clear }
    let kind: Kind
    let tint: Color
    let size: Double

    var body: some View {
        HistoryGlyph(kind: kind).stroke(tint, style: .init(width: 1.5, cap: .round, join: .round))
            .frame(width: size, height: size)
            .desktopDecorativeArtwork()
    }

    private struct HistoryGlyph: Shape {
        let kind: Kind
        func path(in rect: Path.Rect) -> Path {
            func point(_ x: Double, _ y: Double) -> SIMD2<Double> {
                SIMD2(rect.x + rect.width * x / 16, rect.y + rect.height * y / 16)
            }
            let center = point(8, 8)
            let unit = min(rect.width, rect.height) / 16
            switch kind {
            case .trend:
                return Path().move(to: point(2, 12)).addLine(to: point(6, 7)).addLine(to: point(9, 10))
                    .addLine(to: point(14, 3))
            case .stack:
                return DesktopSidebarGlyph(kind: .stack).path(in: rect)
            case .selection:
                return Path().addCircle(center: center, radius: 5 * unit)
                    .addCircle(center: center, radius: 1.5 * unit)
                    .move(to: point(8, 1)).addLine(to: point(8, 4))
                    .move(to: point(8, 12)).addLine(to: point(8, 15))
                    .move(to: point(1, 8)).addLine(to: point(4, 8))
                    .move(to: point(12, 8)).addLine(to: point(15, 8))
            case .clear:
                return Path().move(to: point(4, 4)).addLine(to: point(12, 12))
                    .move(to: point(12, 4)).addLine(to: point(4, 12))
            }
        }
    }
}

struct DesktopFleetHistoryLegendLine: Shape {
    let dash: [Double]

    func path(in rect: Path.Rect) -> Path {
        let y = rect.y + rect.height / 2
        let end = rect.x + rect.width
        var path = Path()
        guard !dash.isEmpty else {
            return path.move(to: SIMD2(rect.x, y)).addLine(to: SIMD2(end, y))
        }
        var x = rect.x
        var index = 0
        while x < end {
            let next = min(end, x + max(1, dash[index % dash.count]))
            if index.isMultiple(of: 2) {
                path = path.move(to: SIMD2(x, y)).addLine(to: SIMD2(next, y))
            }
            x = next
            index += 1
        }
        return path
    }
}
#endif
