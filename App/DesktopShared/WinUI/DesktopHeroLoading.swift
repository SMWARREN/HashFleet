@_spi(Backends) import SwiftCrossUI

#if os(Windows)
import UWP
import WinUI
#elseif os(macOS)
import AppKit
import AppKitBackend
#endif

/// Backend for the hero's existing loading skeleton. It is removed as soon as a reading
/// arrives, and a system motion preference keeps it static without changing its size.
struct DesktopHeroLoading: View {
    let width: Double
    let height: Double
    let label: String
    let tint: SwiftCrossUI.Color

    #if os(Windows)
    let body = EmptyView()

    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        let control = LoadingSweep()
        control.configure()
        return AnyWidget(control).concreteWidget(for: Backend.self)
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        .leafView(size: ViewSize(min(width, proposedSize.width ?? width), height.rounded(.up)))
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: Backend
    ) {
        let control: LoadingSweep = AnyWidget(widget).into()
        control.update(size: layout.size, label: label, color: tint.resolve(in: environment))
        backend.setSize(of: widget, to: layout.size.vector)
    }
    #elseif os(macOS)
    var body: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(tint)
            .frame(width: width, height: height)
            .inspect([.onCreate, .afterUpdate]) { (view: NSView) in
                view.setAccessibilityElement(true)
                view.setAccessibilityRole(.staticText)
                view.setAccessibilityLabel(label)
                view.setAccessibilityIdentifier("dashboard.fleetHashrate")
            }
    }
    #endif
}

#if os(Windows)
@MainActor
private final class LoadingSweep: WinUI.ContentControl {
    private let canvas = WinUI.Canvas()
    private let block = WinUI.Rectangle()
    private let band = WinUI.Rectangle()
    private let viewport = WinUI.RectangleGeometry()
    private let offset = WinUI.TranslateTransform()
    private let settings = UWP.UISettings()
    private var dimensions = ViewSize.zero
    private var animation: WinUI.Storyboard?

    func configure() {
        isTabStop = false
        isHitTestVisible = false
        horizontalContentAlignment = .stretch
        verticalContentAlignment = .stretch
        content = canvas
        canvas.clip = viewport
        canvas.children.append(block)
        canvas.children.append(band)
        for decoration in [canvas, block, band] { AutomationProperties.setAccessibilityView(decoration, .raw) }
        AutomationProperties.setAutomationId(self, "dashboard.fleetHashrate")
        block.radiusX = 4
        block.radiusY = 4
        band.renderTransform = offset
        band.visibility = .collapsed
        let sheen = WinUI.LinearGradientBrush()
        sheen.startPoint = .init(x: 0, y: 0.5)
        sheen.endPoint = .init(x: 1, y: 0.5)
        for (location, alpha): (Double, UInt8) in [(0, 0), (0.5, 71), (1, 0)] {
            let stop = WinUI.GradientStop()
            stop.offset = location
            stop.color = UWP.Color(a: alpha, r: 255, g: 255, b: 255)
            sheen.gradientStops.append(stop)
        }
        band.fill = sheen
        _ = loaded.addHandler { [weak self] _, _ in self?.syncMotion() }
        _ = unloaded.addHandler { [weak self] _, _ in self?.stopMotion() }
    }

    func update(size: ViewSize, label: String, color: SwiftCrossUI.Color.Resolved) {
        AutomationProperties.setName(self, label)
        func byte(_ x: Float) -> UInt8 { UInt8((min(1, max(0, x)) * 255).rounded()) }
        block.fill = WinUI.SolidColorBrush(UWP.Color(a: byte(color.opacity), r: byte(color.red),
                                                       g: byte(color.green), b: byte(color.blue)))
        if dimensions != size {
            stopMotion()
            dimensions = size
            viewport.rect = .init(x: 0, y: 0, width: Float(size.width), height: Float(size.height))
            block.width = size.width
            block.height = size.height
            band.width = max(size.width * 0.6, 24)
            band.height = size.height
        }
        syncMotion()
    }

    private func syncMotion() {
        guard isLoaded, settings.animationsEnabled, !DesktopFleetLoadAnimatedArt.uiTestReduceMotion,
              dimensions.width > 0, dimensions.height > 0 else {
            stopMotion()
            return
        }
        guard animation == nil else { return }
        let hold = WinUI.DiscreteDoubleKeyFrame()
        hold.keyTime = .init(timeSpan: .init(duration: 5_000_000))
        hold.value = -band.width
        let sweep = WinUI.EasingDoubleKeyFrame()
        sweep.keyTime = .init(timeSpan: .init(duration: 18_000_000))
        sweep.value = dimensions.width
        let ease = WinUI.CubicEase()
        ease.easingMode = .easeInOut
        sweep.easingFunction = ease
        let timeline = WinUI.DoubleAnimationUsingKeyFrames()
        timeline.keyFrames.append(hold)
        timeline.keyFrames.append(sweep)
        timeline.repeatBehavior = .init(count: 0, duration: .init(), type: .forever)
        WinUI.Storyboard.setTarget(timeline, offset)
        WinUI.Storyboard.setTargetProperty(timeline, "X")
        let storyboard = WinUI.Storyboard()
        storyboard.children.append(timeline)
        offset.x = -band.width
        do {
            try storyboard.begin()
            band.visibility = .visible
            animation = storyboard
        } catch {
            stopMotion()
        }
    }

    private func stopMotion() {
        try? animation?.stop()
        animation = nil
        band.visibility = .collapsed
    }
}
#endif
