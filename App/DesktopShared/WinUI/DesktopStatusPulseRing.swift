@_spi(Backends) import SwiftCrossUI

#if os(Windows)
import UWP
import WinUI
#endif

extension View {
    func desktopStatusTransitionPulse(isOnline: Bool, color: SwiftCrossUI.Color) -> some View {
        #if os(Windows)
        overlay { DesktopStatusPulseRing(isOnline: isOnline, color: color) }
        #else
        // The AppKit backend is only used by the offscreen compatibility harness.
        // The shipping Mac app presents its existing SwiftUI animation.
        self
        #endif
    }
}

#if os(Windows)
private struct DesktopStatusPulseRing: View {
    let isOnline: Bool
    let color: SwiftCrossUI.Color
    let body = EmptyView()

    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        AnyWidget(DesktopPulseCanvas()).concreteWidget(for: Backend.self)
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
        backend.setSize(of: widget, to: layout.size.vector)
        let canvas: DesktopPulseCanvas = AnyWidget(widget).into()
        canvas.update(size: layout.size, color: color.resolve(in: environment), isOnline: isOnline)
    }
}

private final class DesktopPulseCanvas: WinUI.Canvas {
    private let ring = WinUI.Ellipse()
    private let brush = WinUI.SolidColorBrush()
    private let settings = UWP.UISettings()
    private var transition = FleetStatusTransition()
    private var lastOnline: Bool?
    private var storyboard: WinUI.Storyboard?

    override init() {
        super.init()
        isHitTestVisible = false
        AutomationProperties.setAccessibilityView(self, .raw)
        ring.opacity = 0
        ring.strokeThickness = 1.5
        ring.stroke = brush
        ring.renderTransform = WinUI.CompositeTransform()
        ring.renderTransformOrigin = .init(x: 0.5, y: 0.5)
        children.append(ring)
    }

    func update(size: ViewSize, color: SwiftCrossUI.Color.Resolved, isOnline: Bool) {
        let enabled = isLoaded && settings.animationsEnabled
        let previousOnline = lastOnline
        lastOnline = isOnline
        if !enabled {
            try? storyboard?.stop()
            storyboard = nil
        }
        guard let previousOnline,
              transition.recordChange(from: previousOnline, to: isOnline, animationsEnabled: enabled) else { return }
        ring.width = size.width
        ring.height = size.height
        brush.color = UWP.Color(a: Self.byte(color.opacity), r: Self.byte(color.red),
                                g: Self.byte(color.green), b: Self.byte(color.blue))
        try? storyboard?.stop()
        let next = WinUI.Storyboard()
        addAnimation(to: next, property: "Opacity", from: FleetStatusTransition.peakOpacity, to: 0)
        for axis in ["ScaleX", "ScaleY"] {
            addAnimation(to: next, property: "(UIElement.RenderTransform).(CompositeTransform.\(axis))",
                         from: 1, to: FleetStatusTransition.scale)
        }
        storyboard = next
        try? next.begin()
    }

    private func addAnimation(to storyboard: WinUI.Storyboard, property: String, from: Double, to: Double) {
        let animation = WinUI.DoubleAnimation()
        animation.from = from
        animation.to = to
        animation.duration = .init(timeSpan: .init(duration: Int64(FleetStatusTransition.duration * 10_000_000)),
                                   type: .timeSpan)
        animation.fillBehavior = .stop
        let ease = WinUI.CubicEase()
        ease.easingMode = .easeOut
        animation.easingFunction = ease
        WinUI.Storyboard.setTarget(animation, ring)
        WinUI.Storyboard.setTargetProperty(animation, property)
        storyboard.children.append(animation)
    }

    private static func byte(_ value: Float) -> UInt8 { UInt8((value * 255).rounded()) }
}
#endif
