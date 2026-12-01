import SwiftUI

/// Amber lighting sits behind the live text and controls on setup screens.
struct FleetWelcomeLighting: View {
    enum Placement { case page, hero, wideHero }

    let placement: Placement
    @Environment(\.colorScheme) private var colorScheme

    static let amber = Color(red: 1, green: 0.70, blue: 0.04)
    private static let amberLight = Color(red: 1, green: 0.53, blue: 0.09)

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        ZStack {
            if placement != .page {
                LinearGradient(
                    colors: isDark
                        ? [Color(red: 0.075, green: 0.10, blue: 0.11), FleetTheme.canvas, FleetTheme.charcoal]
                        : [Color(red: 1, green: 0.99, blue: 0.97), .white, FleetTheme.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                RadialGradient(
                    colors: [Self.amberLight.opacity(isDark ? 0.14 : 0.13), .clear],
                    center: .topTrailing, startRadius: 0, endRadius: 215
                )
            } else {
                FleetTheme.canvas
            }
            Canvas { context, size in
                switch placement {
                case .page:
                    drawArc(in: context, size: size, leading: true, rise: 0.13)
                    drawArc(in: context, size: size, leading: false, rise: 0.085)
                case .hero:
                    drawArc(in: context, size: size, leading: true, rise: 0.17, inset: 0.27)
                case .wideHero:
                    drawArc(in: context, size: size, leading: false, rise: 0.24, inset: 0.07)
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func drawArc(
        in context: GraphicsContext, size: CGSize, leading: Bool, rise: CGFloat, inset: CGFloat = 0
    ) {
        let span = min(size.width * 0.60, placement == .page ? 620 : 460)
        let height = min(size.height * rise, placement == .page ? 158 : 108)
        let edge = size.height * inset
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: leading ? x : size.width - x, y: leading ? y : size.height - y)
        }
        let start = point(-6, height + edge)
        let end = point(span, edge - 6)
        let arc = Path { path in
            path.move(to: start)
            path.addQuadCurve(to: end, control: point(span * 0.28, edge))
        }
        let strength = placement == .page ? 1.0 : 0.72
        let highlight = Color(red: 1, green: 0.81, blue: 0.37)
        let shading = GraphicsContext.Shading.linearGradient(
            Gradient(stops: [
                .init(color: Self.amberLight.opacity((isDark ? 0.58 : 0.30) * strength), location: 0),
                .init(color: (isDark ? highlight : Self.amber).opacity((isDark ? 0.98 : 0.40) * strength), location: 0.27),
                .init(color: Self.amberLight.opacity(isDark ? 0.18 : 0.08), location: 0.74),
                .init(color: .clear, location: 1)
            ]),
            startPoint: start,
            endPoint: end
        )
        context.drawLayer { glow in
            glow.addFilter(.blur(radius: 12))
            glow.stroke(arc, with: shading, lineWidth: isDark ? 14 : 10)
        }
        context.stroke(arc, with: shading, lineWidth: isDark ? 1.25 : 1)
    }
}
