import Foundation
@_spi(Backends) import SwiftCrossUI

#if os(Windows)
import UWP
import WinUI
import WindowsFoundation

/// Decorative leaf only. Layout, palette and trail geometry come from FleetWelcomeLighting.
struct DesktopWelcomeLighting: View {
    let lighting: FleetWelcomeLighting
    let dark: Bool
    let body = EmptyView()

    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        AnyWidget(LightingSurface()).concreteWidget(for: Backend.self)
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        .leafView(size: ViewSize(proposedSize.width ?? 0, proposedSize.height ?? 0))
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: Backend
    ) {
        let surface: LightingSurface = AnyWidget(widget).into()
        backend.setSize(of: widget, to: layout.size.vector)
        surface.update(lighting: lighting, dark: dark, size: layout.size, environment: environment)
    }
}

private final class LightingSurface: WinUI.Canvas {
    private let basePanel = WinUI.Border()
    private let bloom = WinUI.Border()
    private let trails = WinUI.Canvas()
    private let rim = WinUI.Rectangle()
    private var lastInput: Input?

    private struct Input: Equatable {
        let mode: FleetWelcomeLighting.Placement
        let width: Double
        let height: Double
        let dark: Bool
    }

    override init() {
        super.init()
        isHitTestVisible = false
        for element in [self, basePanel, bloom, trails, rim] {
            WinUI.AutomationProperties.setAccessibilityView(element, .raw)
        }
        children.append(basePanel)
        children.append(bloom)
        children.append(trails)
        children.append(rim)
    }

    @MainActor
    func update(lighting: FleetWelcomeLighting, dark: Bool, size: ViewSize, environment: EnvironmentValues) {
        guard size.width > 0, size.height > 0 else { return }
        let input = Input(mode: lighting.placement, width: size.width, height: size.height, dark: dark)
        guard lastInput != input else { return }
        lastInput = input
        let isPage = lighting.placement == .page
        let showsHeroRim = lighting.placement == .wideHero
        let radius = showsHeroRim ? FleetWelcomeLighting.heroCornerRadius : 0
        for panel in [basePanel, bloom] {
            panel.cornerRadius = .init(topLeft: radius, topRight: radius, bottomRight: radius, bottomLeft: radius)
            panel.width = size.width
            panel.height = size.height
        }
        basePanel.background = isPage ? WinUI.SolidColorBrush(Self.color(FleetTheme.canvas, in: environment))
            : Self.linear(Self.stops(lighting.baseColors(dark: dark)), in: environment)
        bloom.visibility = isPage ? .collapsed : .visible
        if !isPage {
            let brush = WinUI.RadialGradientBrush()
            brush.center = .init(x: 1, y: 0)
            brush.gradientOrigin = brush.center
            brush.radiusX = 215 / size.width
            brush.radiusY = 215 / size.height
            for stop in Self.stops(FleetWelcomeLighting.bloomColors(dark: dark)) {
                brush.gradientStops.append(Self.stop(stop, in: environment))
            }
            bloom.background = brush
        }

        trails.width = size.width
        trails.height = size.height
        trails.children.clear()
        // XAML paths have no SwiftUI Canvas blur. Soft nested strokes retain the same
        // trail, direction, and transparent fade without drawing a bitmap on each resize.
        let clip = WinUI.RectangleGeometry()
        clip.rect = .init(x: 0, y: 0, width: Float(size.width), height: Float(size.height))
        trails.clip = clip
        for curve in lighting.arcs(size: CGSize(width: size.width, height: size.height)) {
            let start = Self.point(curve.start)
            let end = Self.point(curve.end)
            let brush = Self.linear(lighting.trailStops(dark: dark), from: start, to: end,
                                    absolute: true, in: environment)
            for (width, opacity) in [(dark ? 24.0 : 18.0, 0.09), (dark ? 14.0 : 10.0, 0.14),
                                     (dark ? 8.0 : 5.0, 0.22), (dark ? 1.25 : 1.0, 1.0)] {
                let segment = WinUI.QuadraticBezierSegment()
                segment.point1 = Self.point(curve.control)
                segment.point2 = end
                let figure = WinUI.PathFigure()
                figure.startPoint = start
                figure.isFilled = false
                figure.segments.append(segment)
                let geometry = WinUI.PathGeometry()
                geometry.figures.append(figure)
                let path = WinUI.Path()
                path.stretch = .none
                path.data = geometry
                path.stroke = brush
                path.strokeThickness = width
                path.opacity = opacity
                WinUI.AutomationProperties.setAccessibilityView(path, .raw)
                trails.children.append(path)
            }
        }

        rim.visibility = showsHeroRim ? .visible : .collapsed
        if showsHeroRim {
            rim.width = size.width
            rim.height = size.height
            rim.radiusX = radius
            rim.radiusY = radius
            rim.strokeThickness = 1
            rim.stroke = Self.linear(Self.stops(FleetWelcomeLighting.heroBorderColors),
                                     in: environment)
        }
    }

    private static func point(_ p: CGPoint) -> WindowsFoundation.Point {
        .init(x: Float(p.x), y: Float(p.y))
    }

    private static func stops(_ colors: [SwiftCrossUI.Color]) -> [SwiftCrossUI.Gradient.Stop] {
        colors.enumerated().map {
            .init(color: $0.element, location: Double($0.offset) / Double(max(1, colors.count - 1)))
        }
    }

    @MainActor
    private static func color(_ color: SwiftCrossUI.Color, in environment: EnvironmentValues) -> UWP.Color {
        let c = color.resolve(in: environment)
        func byte(_ x: Float) -> UInt8 { UInt8((min(1, max(0, x)) * 255).rounded()) }
        return .init(a: byte(c.opacity), r: byte(c.red), g: byte(c.green), b: byte(c.blue))
    }

    @MainActor
    private static func stop(_ stop: SwiftCrossUI.Gradient.Stop, in environment: EnvironmentValues) -> WinUI.GradientStop {
        let result = WinUI.GradientStop()
        result.offset = stop.location
        result.color = color(stop.color, in: environment)
        return result
    }

    @MainActor
    private static func linear(
        _ stops: [SwiftCrossUI.Gradient.Stop], from: WindowsFoundation.Point = .init(x: 0, y: 0),
        to: WindowsFoundation.Point = .init(x: 1, y: 1), absolute: Bool = false, in environment: EnvironmentValues
    ) -> WinUI.LinearGradientBrush {
        let brush = WinUI.LinearGradientBrush()
        brush.mappingMode = absolute ? .absolute : .relativeToBoundingBox
        brush.startPoint = from
        brush.endPoint = to
        for entry in stops { brush.gradientStops.append(stop(entry, in: environment)) }
        return brush
    }
}
#else
import AppKit
import AppKitBackend

/// AppKit supplies the offscreen compatibility harness, not the shipping Mac renderer.
struct DesktopWelcomeLighting: View {
    let lighting: FleetWelcomeLighting
    let dark: Bool

    var body: some View {
        ZStack {
            if lighting.placement == .page {
                FleetTheme.canvas
            } else {
                LinearGradient(colors: lighting.baseColors(dark: dark), startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: FleetWelcomeLighting.bloomColors(dark: dark), center: .topTrailing,
                               startRadius: 0, endRadius: 215)
            }
            LightingTrail(lighting: lighting)
                .stroke(FleetWelcomeLighting.amber.opacity(dark ? 0.32 : 0.20),
                        style: StrokeStyle(width: dark ? 1.25 : 1))
            if lighting.placement == .wideHero {
                RoundedRectangle(cornerRadius: FleetWelcomeLighting.heroCornerRadius)
                    .stroke(FleetWelcomeLighting.amber.opacity(0.32), style: StrokeStyle(width: 1))
            }
        }
        .inspect(.onCreate) { (root: NSView) in
            root.setAccessibilityElement(false)
            if lighting.placement == .wideHero {
                root.wantsLayer = true
                root.layer?.cornerRadius = FleetWelcomeLighting.heroCornerRadius
                root.clipsToBounds = true
            }
        }
    }

    private struct LightingTrail: Shape {
        let lighting: FleetWelcomeLighting

        func path(in rect: SwiftCrossUI.Path.Rect) -> SwiftCrossUI.Path {
            func point(_ point: CGPoint) -> SIMD2<Double> { SIMD2(rect.x + point.x, rect.y + point.y) }
            return lighting.arcs(size: CGSize(width: rect.width, height: rect.height)).reduce(.init()) { path, arc in
                path.move(to: point(arc.start)).addQuadCurve(control: point(arc.control), to: point(arc.end))
            }
        }
    }
}
#endif
