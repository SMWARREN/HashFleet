#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif

/// Amber lighting sits behind the live text and controls on setup screens.
struct FleetWelcomeLighting: View {
    enum Placement { case page, hero, wideHero }

    let placement: Placement
    @Environment(\.colorScheme) private var colorScheme

    static let amber = Color(red: 1, green: 0.70, blue: 0.04)
    private static let amberLight = Color(red: 1, green: 0.53, blue: 0.09)
    static let heroCornerRadius: Double = 22

    private var isDark: Bool { colorScheme == .dark }

    static var heroBorderColors: [Color] { [amber.opacity(0.42), FleetTheme.separator, amber.opacity(0.20)] }

    func baseColors(dark: Bool) -> [Color] {
        dark ? [Color(red: 0.075, green: 0.10, blue: 0.11), FleetTheme.canvas, FleetTheme.charcoal]
            : [Color(red: 1, green: 0.99, blue: 0.97), .white, FleetTheme.surface]
    }

    static func bloomColors(dark: Bool) -> [Color] {
        [amberLight.opacity(dark ? 0.14 : 0.13), .clear]
    }

    var body: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopWelcomeLighting(lighting: self, dark: isDark)
        #else
        ZStack {
            if placement != .page {
                LinearGradient(
                    colors: baseColors(dark: isDark),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: Self.bloomColors(dark: isDark),
                    center: .topTrailing, startRadius: 0, endRadius: 215
                )
            } else {
                FleetTheme.canvas
            }
            Canvas { context, size in
                for curve in arcs(size: size) { drawArc(in: context, curve: curve) }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        #endif
    }

    struct Arc: Equatable {
        let start: CGPoint
        let control: CGPoint
        let end: CGPoint
    }

    nonisolated func arcs(size: CGSize) -> [Arc] {
        switch placement {
        case .page: [arc(size: size, leading: true, rise: 0.13), arc(size: size, leading: false, rise: 0.085)]
        case .hero: [arc(size: size, leading: true, rise: 0.17, inset: 0.27)]
        case .wideHero: [arc(size: size, leading: false, rise: 0.24, inset: 0.07)]
        }
    }

    nonisolated private func arc(size: CGSize, leading: Bool, rise: CGFloat, inset: CGFloat = 0) -> Arc {
        let span = min(size.width * 0.60, placement == .page ? 620 : 460)
        let height = min(size.height * rise, placement == .page ? 158 : 108)
        let edge = size.height * inset
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: leading ? x : size.width - x, y: leading ? y : size.height - y)
        }
        return Arc(start: point(-6, height + edge), control: point(span * 0.28, edge), end: point(span, edge - 6))
    }

    func trailStops(dark: Bool) -> [Gradient.Stop] {
        let strength = placement == .page ? 1.0 : 0.72
        let highlight = Color(red: 1, green: 0.81, blue: 0.37)
        return [
            .init(color: Self.amberLight.opacity((dark ? 0.58 : 0.30) * strength), location: 0),
            .init(color: (dark ? highlight : Self.amber).opacity((dark ? 0.98 : 0.40) * strength), location: 0.27),
            .init(color: Self.amberLight.opacity(dark ? 0.18 : 0.08), location: 0.74),
            .init(color: .clear, location: 1)
        ]
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    private func drawArc(in context: GraphicsContext, curve: Arc) {
        let arc = Path { path in
            path.move(to: curve.start)
            path.addQuadCurve(to: curve.end, control: curve.control)
        }
        let shading = GraphicsContext.Shading.linearGradient(
            Gradient(stops: trailStops(dark: isDark)), startPoint: curve.start, endPoint: curve.end
        )
        context.drawLayer { glow in
            glow.addFilter(.blur(radius: 12))
            glow.stroke(arc, with: shading, lineWidth: isDark ? 14 : 10)
        }
        context.stroke(arc, with: shading, lineWidth: isDark ? 1.25 : 1)
    }
    #endif
}
