#if os(Windows)
import Foundation
import SwiftCrossUI
import UWP
import WinUI
import WindowsFoundation

/// A native overlay and clipping/input adapter. No screen or navigation state lives here.
/// Disabled content inherits WinUI's native focus and activation restriction, even when
/// an individual SwiftCrossUI modifier would otherwise re-enable a descendant.
final class DesktopGuidedNativeHost: WinUI.Canvas {
    private let restrictedPage = WinUI.ContentControl()
    private let clipRect = WinUI.RectangleGeometry()
    private let scrim = WinUI.Path()
    private let border = WinUI.Border()
    private let activation = WinUI.Button()
    private let highlight = WinUI.TextBlock()
    private let cue = WinUI.Border()
    private let cueGlyph = WinUI.TextBlock()
    private let waiting = WinUI.TextBlock()
    private weak var target: WinUI.FrameworkElement?
    private var presentation: DesktopGuidedAppearance?
    private var expectedSize = ViewSize.zero
    private var revealTask: Task<Void, Never>?
    private var displayed: CGRect?
    private var displayedSize: CGRect?
    private var needsAutomationRefresh = true
    private var activationGate = DesktopGuidedActivationGate()

    @MainActor
    init(page: WinUI.FrameworkElement) {
        super.init()
        clip = clipRect
        restrictedPage.content = page
        restrictedPage.horizontalContentAlignment = .left
        restrictedPage.verticalContentAlignment = .top
        restrictedPage.borderThickness = .init()
        restrictedPage.padding = .init()
        restrictedPage.isEnabled = false
        restrictedPage.isTabStop = false
        restrictedPage.isHitTestVisible = false
        AutomationProperties.setAccessibilityView(restrictedPage, .raw)
        children.append(restrictedPage)

        scrim.stretch = .none
        border.borderThickness = .init(left: 2, top: 2, right: 2, bottom: 2)
        let radius = Double(DesktopGuidedAppearance.radius)
        border.cornerRadius = .init(topLeft: radius, topRight: radius, bottomRight: radius, bottomLeft: radius)
        for decoration in [scrim as WinUI.FrameworkElement, border, cue] {
            decoration.isHitTestVisible = false
            AutomationProperties.setAccessibilityView(decoration, .raw)
        }
        children.append(scrim)
        children.append(border)

        let clear = WinUI.SolidColorBrush(UWP.Color(a: 1, r: 255, g: 255, b: 255))
        activation.background = clear
        activation.borderBrush = clear
        activation.borderThickness = .init()
        activation.padding = .init()
        activation.minWidth = 0
        activation.minHeight = 0
        activation.useSystemFocusVisuals = true
        if let resources = activation.resources {
            for suffix in ["PointerOver", "Pressed", "Disabled"] {
                _ = resources.insert("ButtonBackground\(suffix)", clear)
                _ = resources.insert("ButtonBorderBrush\(suffix)", clear)
            }
        }
        AutomationProperties.setAutomationId(activation, "tour.tapTarget")
        activation.click.addHandler { [weak self] _, _ in MainActor.assumeIsolated { self?.activate() } }
        children.append(activation)

        highlight.text = " "
        highlight.isHitTestVisible = false
        AutomationProperties.setAutomationId(highlight, "tour.highlight")
        children.append(highlight)
        AutomationProperties.setAccessibilityView(highlight, .content)
        cueGlyph.text = "\u{E8B0}"
        cueGlyph.fontFamily = WinUI.FontFamily("Segoe MDL2 Assets")
        cueGlyph.fontSize = 15
        cueGlyph.textAlignment = .center
        cueGlyph.horizontalAlignment = .center
        cueGlyph.verticalAlignment = .center
        AutomationProperties.setAccessibilityView(cueGlyph, .raw)
        cue.cornerRadius = .init(topLeft: 13, topRight: 13, bottomRight: 13, bottomLeft: 13)
        cue.child = cueGlyph
        children.append(cue)

        waiting.text = DesktopGuidedAppearance.waitingTitle
        waiting.textAlignment = .center
        waiting.isHitTestVisible = false
        AutomationProperties.setAutomationId(waiting, "tour.preparing")
        children.append(waiting)
        AutomationProperties.setAutomationId(self, "tour.spotlight")
        present(nil, in: .zero)
        loaded.addHandler { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.needsAutomationRefresh = true
                self?.scheduleReveal()
            }
        }
        unloaded.addHandler { [weak self] _, _ in
            MainActor.assumeIsolated {
                self?.revealTask?.cancel()
                self?.revealTask = nil
                self?.present(nil, in: .zero)
            }
        }
        layoutUpdated.addHandler { [weak self] _, _ in
            MainActor.assumeIsolated { self?.updateGuidedViewportLayout() }
        }
    }

    @MainActor
    func configure(target: WinUI.FrameworkElement?, size: ViewSize, presentation: DesktopGuidedAppearance) {
        let invalidated = self.target !== target || expectedSize != size || self.presentation?.interactive != presentation.interactive
        self.target = target
        expectedSize = size
        self.presentation = presentation
        activationGate.configure(presentation)
        needsAutomationRefresh = true
        AutomationProperties.setName(activation, presentation.title)
        AutomationProperties.setName(highlight, "Highlighted area: \(presentation.title)")
        scrim.fill = Self.brush(presentation.scrim)
        border.borderBrush = Self.brush(presentation.accent)
        cue.background = Self.brush(presentation.accent)
        cueGlyph.foreground = Self.brush(presentation.buttonInk)
        if invalidated {
            revealTask?.cancel()
            revealTask = nil
            restrictedPage.width = size.width
            restrictedPage.height = size.height
            let bounds = CGRect(x: 0, y: 0, width: size.width, height: size.height)
            clipRect.rect = Self.native(bounds)
            displayedSize = nil
            present(nil, in: bounds)
        }
        if isLoaded, let page = restrictedPage.content as? WinUI.FrameworkElement { hideFromInteractiveAutomation(page) }
        if invalidated { scheduleReveal() }
    }

    @MainActor
    private func updateGuidedViewportLayout() {
        guard isLoaded else { return }
        if needsAutomationRefresh, let page = restrictedPage.content as? WinUI.FrameworkElement {
            needsAutomationRefresh = false
            hideFromInteractiveAutomation(page)
        }
        let bounds = CGRect(x: 0, y: 0, width: expectedSize.width, height: expectedSize.height)
        present(measuredTarget(in: bounds), in: bounds)
    }

    /// A disabled native ancestor excludes keyboard/pointer/automation invocation. Raw view
    /// removes the sample's decorations and inactive controls from normal Narrator traversal.
    @MainActor
    private func hideFromInteractiveAutomation(_ page: WinUI.FrameworkElement) {
        var pending: [WinUI.DependencyObject] = [page]
        while let item = pending.popLast() {
            let view = WinUI.AutomationProperties.getAccessibilityView(item)
            if view != .raw { WinUI.AutomationProperties.setAccessibilityView(item, .raw) }
            for index in 0..<WinUI.VisualTreeHelper.getChildrenCount(item) {
                if let child = WinUI.VisualTreeHelper.getChild(item, index) { pending.append(child) }
            }
        }
    }

    @MainActor
    private func scheduleReveal() {
        guard isLoaded, target != nil, revealTask == nil else { return }
        revealTask = Task { @MainActor [weak self] in
            for delay in [0, 40, 120] {
                do { try await Task.sleep(for: .milliseconds(delay)) } catch { return }
                guard let self else { return }
                if let target = self.target, target.isLoaded,
                   let chain = self.ancestors(of: target), let scroll = chain.compactMap({ $0 as? WinUI.ScrollViewer }).first,
                   let region = self.rect(of: target, relativeTo: scroll),
                   scroll.viewportHeight > 0, FleetTourGeometry.isValid(region, in: region) {
                    let readingHeight = min(region.height, max(1, scroll.viewportHeight - 24))
                    let options = WinUI.BringIntoViewOptions()
                    options.animationDesired = false
                    options.verticalAlignmentRatio = 0.45
                    options.targetRect = Self.native(.init(x: 0, y: 0, width: Double(target.renderSize.width), height: readingHeight))
                    try? target.startBringIntoView(options)
                }
                self.updateGuidedViewportLayout()
            }
            self?.revealTask = nil
        }
    }

    @MainActor
    private func ancestors(of target: WinUI.FrameworkElement) -> [WinUI.FrameworkElement]? {
        guard target.visibility == .visible else { return nil }
        var chain: [WinUI.FrameworkElement] = []
        var ancestor = WinUI.VisualTreeHelper.getParent(target)
        while let element = ancestor {
            if element == restrictedPage { return chain }
            if let view = element as? WinUI.FrameworkElement {
                guard view.visibility == .visible else { return nil }
                chain.append(view)
            }
            ancestor = WinUI.VisualTreeHelper.getParent(element)
        }
        return nil
    }

    @MainActor
    private func measuredTarget(in bounds: CGRect) -> CGRect? {
        guard let target, target.isLoaded, let chain = ancestors(of: target),
              var region = rect(of: target, relativeTo: self) else { return nil }
        for ancestor in chain {
            if let scroll = ancestor as? WinUI.ScrollViewer {
                let viewport = WindowsFoundation.Rect(x: 0, y: 0, width: Float(scroll.viewportWidth), height: Float(scroll.viewportHeight))
                guard let clip = rect(of: scroll, relativeTo: self, using: viewport) else { return nil }
                region = region.intersection(clip)
            }
            if let clip = ancestor.clip {
                guard let visible = rect(of: ancestor, relativeTo: self, using: clip.rect) else { return nil }
                region = region.intersection(visible)
            }
        }
        return FleetTourGeometry.clippedTarget(region, outset: 0, in: bounds)
    }

    @MainActor
    private func rect(of element: WinUI.FrameworkElement, relativeTo parent: WinUI.FrameworkElement,
                      using rect: WindowsFoundation.Rect? = nil) -> CGRect? {
        let local = rect ?? .init(x: 0, y: 0, width: element.renderSize.width, height: element.renderSize.height)
        guard let conversion = try? element.transformToVisual(parent),
              let result = try? conversion.transformBounds(local) else { return nil }
        return CGRect(x: Double(result.x), y: Double(result.y), width: Double(result.width), height: Double(result.height))
    }

    @MainActor
    private func present(_ region: CGRect?, in bounds: CGRect) {
        guard region != displayed || bounds != displayedSize else { return }
        displayed = region
        displayedSize = bounds
        let hole = region.flatMap { FleetTourGeometry.clippedTarget($0, outset: FleetTourGeometry.highlightOutset, in: bounds) }
        let geometry = WinUI.PathGeometry()
        geometry.fillRule = .evenOdd
        if bounds.width > 0, bounds.height > 0 {
            geometry.figures.append(Self.figure(bounds, radius: 0))
            if let hole { geometry.figures.append(Self.figure(hole, radius: DesktopGuidedAppearance.radius)) }
        }
        scrim.data = geometry
        border.visibility = hole == nil ? .collapsed : .visible
        if let hole { Self.place(border, in: hole) }
        let interactive = presentation?.interactive == true
        activation.visibility = region != nil && interactive ? .visible : .collapsed
        activation.isTabStop = region != nil && interactive
        activation.isEnabled = region != nil && interactive
        highlight.visibility = region != nil && !interactive ? .visible : .collapsed
        cue.visibility = region != nil && interactive ? .visible : .collapsed
        if let region {
            Self.place(activation, in: region)
            Self.place(highlight, in: region)
            Self.place(cue, in: .init(x: max(0, min(bounds.width - 26, region.maxX - 16)),
                                     y: max(0, region.minY - 14), width: 26, height: 26))
        }
        waiting.visibility = region == nil ? .visible : .collapsed
        Self.place(waiting, in: .init(x: 0, y: max(0, bounds.midY - 12), width: bounds.width, height: 24))
    }

    @MainActor
    private func activate() {
        guard let presentation, presentation.interactive, let displayed, let bounds = displayedSize,
              displayed == measuredTarget(in: bounds), activationGate.take() else { return }
        presentation.action()
    }

    private static func native(_ rect: CGRect) -> WindowsFoundation.Rect {
        .init(x: Float(rect.minX), y: Float(rect.minY), width: Float(rect.width), height: Float(rect.height))
    }

    private static func place(_ element: WinUI.FrameworkElement, in rect: CGRect) {
        Canvas.setLeft(element, Double(rect.minX))
        Canvas.setTop(element, Double(rect.minY))
        element.width = Double(rect.width)
        element.height = Double(rect.height)
    }

    private static func brush(_ color: SwiftCrossUI.Color.Resolved) -> WinUI.SolidColorBrush {
        func byte(_ value: Float) -> UInt8 { UInt8((min(1, max(0, value)) * 255).rounded()) }
        return WinUI.SolidColorBrush(UWP.Color(a: byte(color.opacity), r: byte(color.red),
                                              g: byte(color.green), b: byte(color.blue)))
    }

    private static func figure(_ rect: CGRect, radius: CGFloat) -> WinUI.PathFigure {
        let x = rect.minX, y = rect.minY, r = min(radius, rect.width / 2, rect.height / 2)
        let right = rect.maxX, bottom = rect.maxY
        func point(_ x: CGFloat, _ y: CGFloat) -> WindowsFoundation.Point { .init(x: Float(x), y: Float(y)) }
        let figure = WinUI.PathFigure()
        figure.startPoint = point(x + r, y)
        figure.isFilled = true
        figure.isClosed = true
        func line(_ x: CGFloat, _ y: CGFloat) {
            let line = WinUI.LineSegment()
            line.point = point(x, y)
            figure.segments.append(line)
        }
        func corner(_ x: CGFloat, _ y: CGFloat, toX: CGFloat, toY: CGFloat) {
            guard r > 0 else { return }
            let curve = WinUI.QuadraticBezierSegment()
            curve.point1 = point(x, y)
            curve.point2 = point(toX, toY)
            figure.segments.append(curve)
        }
        line(right - r, y)
        corner(right, y, toX: right, toY: y + r)
        line(right, bottom - r)
        corner(right, bottom, toX: right - r, toY: bottom)
        line(x + r, bottom)
        corner(x, bottom, toX: x, toY: bottom - r)
        line(x, y + r)
        corner(x, y, toX: x + r, toY: y)
        return figure
    }
}
#endif
