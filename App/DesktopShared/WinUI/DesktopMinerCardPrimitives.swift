import Foundation
@_spi(Backends) import SwiftCrossUI
import HashFleetCore
#if os(Windows)
import UWP
import WinUI
import WinUIBackend
#elseif os(macOS)
import AppKit
import AppKitBackend
#endif

/// OS-only primitives for the original MinerOverviewCard, not another card composition.
struct DesktopMinerStatusBadge: View {
    let state: FleetMinerPresentationState

    private var symbol: String {
        switch state {
        case .sample: "sparkles"
        case .loading, .connecting, .reconnecting: "clock"
        case .live: "bolt.circle"
        case .online: "checkmark.circle"
        case .stale, .unreachable: "exclamationmark.triangle"
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            DesktopMinerCardGlyph(symbol: symbol).fill(state.color)
                .frame(width: 13, height: 13)
                .desktopDecorativeArtwork()
            DesktopReadingText(text: state.title, oneLine: true, exposeAsElement: true)
                .foregroundColor(FleetTheme.ink)
        }
        .fleetFont(.footnote, weight: .semibold)
        .desktopStatusTransitionPulse(isOnline: state.isOperational, color: state.color)
    }
}

/// Font-independent equivalents of the original symbols. Their adjacent text owns speech.
struct DesktopMinerCardGlyph: SwiftCrossUI.Shape {
    let symbol: String
    typealias Path = SwiftCrossUI.Path

    func path(in rect: Path.Rect) -> Path {
        func p(_ x: Double, _ y: Double) -> SIMD2<Double> {
            SIMD2(rect.x + rect.width * x / 12, rect.y + rect.height * y / 12)
        }
        func line(_ points: [(Double, Double)], width: Double = 0.9) -> Path {
            guard points.count > 1 else { return Path() }
            return zip(points, points.dropFirst()).reduce(Path()) { path, pair in
                let (a, b) = pair
                let dx = b.0 - a.0, dy = b.1 - a.1
                let length = max(0.01, (dx * dx + dy * dy).squareRoot())
                let ox = -dy * width / length / 2, oy = dx * width / length / 2
                return path.move(to: p(a.0 + ox, a.1 + oy)).addLine(to: p(b.0 + ox, b.1 + oy))
                    .addLine(to: p(b.0 - ox, b.1 - oy)).addLine(to: p(a.0 - ox, a.1 - oy))
                    .addLine(to: p(a.0 + ox, a.1 + oy))
            }
        }
        func ring() -> Path {
            // Opposite winding makes a true hollow circle rather than an opaque disk.
            let path = Path().addCircle(center: p(6, 6), radius: min(rect.width, rect.height) * 0.46)
            let n = 32
            var result = path.move(to: p(10.4, 6))
            for i in 1...n {
                let angle = -Double(i) * 2 * .pi / Double(n)
                result = result.addLine(to: p(6 + 4.4 * cos(angle), 6 + 4.4 * sin(angle)))
            }
            return result
        }
        switch symbol {
        case "chevron.forward":
            return line([(3.4, 1.2), (8, 6), (3.4, 10.8)], width: 1.6)
        case "flame.fill":
            return DesktopSidebarStatusGlyph(isOffline: false).path(in: rect)
        case "sparkles":
            func sparkle(_ x: Double, _ y: Double, _ r: Double, _ path: Path) -> Path {
                path.move(to: p(x, y - r)).addLine(to: p(x + r * 0.26, y - r * 0.26))
                    .addLine(to: p(x + r, y)).addLine(to: p(x + r * 0.26, y + r * 0.26))
                    .addLine(to: p(x, y + r)).addLine(to: p(x - r * 0.26, y + r * 0.26))
                    .addLine(to: p(x - r, y)).addLine(to: p(x - r * 0.26, y - r * 0.26))
                    .addLine(to: p(x, y - r))
            }
            return sparkle(7.5, 7, 4.3, sparkle(2.7, 2.6, 2.3, Path()))
        case "wifi.exclamationmark":
            let wifi = Path().move(to: p(0.5, 3.5))
                .addQuadCurve(control: p(5.4, -0.4), to: p(10.3, 3.5))
                .addLine(to: p(9.4, 4.5)).addQuadCurve(control: p(5.4, 1.4), to: p(1.4, 4.5))
                .addLine(to: p(0.5, 3.5)).move(to: p(2.6, 5.8))
                .addQuadCurve(control: p(5.4, 3.7), to: p(8.2, 5.8))
                .addLine(to: p(7.3, 6.8)).addQuadCurve(control: p(5.4, 5.4), to: p(3.5, 6.8))
                .addLine(to: p(2.6, 5.8)).addCircle(center: p(5.4, 9), radius: rect.width * 0.08)
            return append(line([(10.6, 6), (10.6, 8.4)], width: 1), to: wifi)
                .addCircle(center: p(10.6, 10), radius: rect.width * 0.045)
        case "exclamationmark.triangle":
            return Path().move(to: p(6, 0.5)).addLine(to: p(11.5, 11)).addLine(to: p(0.5, 11))
                .addLine(to: p(6, 0.5)).move(to: p(6, 2.7)).addLine(to: p(2.2, 10))
                .addLine(to: p(9.8, 10)).addLine(to: p(6, 2.7))
                .move(to: p(5.5, 4.2)).addLine(to: p(6.5, 4.2)).addLine(to: p(6.4, 7.5))
                .addLine(to: p(5.6, 7.5)).addLine(to: p(5.5, 4.2))
                .addCircle(center: p(6, 8.8), radius: min(rect.width, rect.height) * 0.045)
        case "checkmark.circle":
            return append(line([(3, 6), (5.2, 8.1), (8.8, 3.8)], width: 1.1), to: ring())
        case "bolt.circle":
            let bolt = Path().move(to: p(6.9, 2.4)).addLine(to: p(3.6, 6.6))
                .addLine(to: p(5.8, 6.6)).addLine(to: p(5.1, 9.6)).addLine(to: p(8.4, 5.3))
                .addLine(to: p(6.2, 5.3)).addLine(to: p(6.9, 2.4))
            return append(bolt, to: ring())
        case "clock.arrow.circlepath":
            let arrow = line([(8.9, 1.3), (10.9, 1.6), (10.5, 3.6)], width: 1.1)
            return append(arrow, to: append(line([(6, 2.7), (6, 6), (8.3, 7.4)], width: 1), to: ring()))
        default: // clock
            return append(line([(6, 2.7), (6, 6), (8.3, 7.4)], width: 1), to: ring())
        }
    }

    private func append(_ path: Path, to base: Path) -> Path {
        base.addSubpath(path)
    }
}

/// The exact checked-in coin PNG, with its own transparent circular artwork.
/// No remote artwork lookup or ticker replacement is used for a known coin.
struct DesktopMinerCoinIcon: View {
    let coin: MiningPoolCoin
    let ticker: String
    let size: Double

    nonisolated static func resourceName(for coin: MiningPoolCoin) -> String {
        switch coin {
        case .btc: "coin-bitcoin"
        case .bch: "coin-bitcoin-cash"
        case .bc2: "coin-bitcoin-ii"
        case .bch2: "coin-bitcoin-cash-ii"
        case .xec: "coin-ecash"
        case .dgb: "coin-digibyte"
        }
    }

    nonisolated static func resourceURL(for coin: MiningPoolCoin, in bundle: Bundle = .moduleOrMain) -> URL? {
        bundle.url(forResource: resourceName(for: coin), withExtension: "png")
    }

    var body: some View {
        Group {
            if let url = Self.resourceURL(for: coin) {
                Image(url).resizable().frame(width: size * 0.84, height: size * 0.84)
            }
        }
        .frame(width: size, height: size)
        .inspect([.onCreate, .afterUpdate]) { (view: NativeMinerCardView) in
            #if os(Windows)
            AutomationProperties.setAccessibilityView(view, .raw)
            #else
            view.wantsLayer = true
            view.layer?.cornerRadius = size / 2
            view.layer?.masksToBounds = true
            view.setAccessibilityElement(false)
            #endif
        }
    }
}

#if os(Windows)
private typealias NativeMinerCardView = WinUI.FrameworkElement
#else
private typealias NativeMinerCardView = NSView
#endif

extension View {
    func desktopMinerCardIdentifier(_ identifier: String) -> some View {
        inspect([.onCreate, .afterUpdate]) { (view: NativeMinerCardView) in
            #if os(Windows)
            AutomationProperties.setAutomationId(view, identifier)
            #else
            view.setAccessibilityIdentifier(identifier)
            #endif
        }
    }

    /// The visible unit/title is already part of the adjacent reading's spoken label.
    func desktopMinerCardDecoration() -> some View {
        inspect([.onCreate, .afterUpdate]) { (view: NativeMinerCardView) in
            #if os(Windows)
            AutomationProperties.setItemType(view, "hashfleet.minerCard.decoration")
            AutomationProperties.setName(view, "")
            AutomationProperties.setAccessibilityView(view, .raw)
            #else
            view.setAccessibilityIdentifier("hashfleet.minerCard.decoration")
            view.setAccessibilityLabel("")
            view.setAccessibilityElement(false)
            #endif
        }
    }
}

/// Native grouping for SwiftUI's `.accessibilityElement(children: .combine)` and hint.
/// The parent owns navigation. This container introduces no button, focus stop or action.
struct DesktopMinerCardAccessibility<Content: View>: View {
    let content: Content
    let hint: String
    let body = EmptyView()

    func children<Backend: BaseAppBackend>(
        backend: Backend,
        snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren {
        MinerCardSingleChild(node: AnyViewGraphNode(for: content, backend: backend, environment: environment))
    }

    func asWidget<Backend: BaseAppBackend>(_ children: any ViewGraphNodeChildren, backend: Backend) -> Backend.Widget {
        #if os(Windows)
        let group = WinUI.ContentControl()
        group.isTabStop = false
        group.horizontalContentAlignment = .stretch
        group.verticalContentAlignment = .stretch
        let nativeChild: WinUI.FrameworkElement = AnyWidget(children.widgets(for: backend)[0]).into()
        group.content = nativeChild
        group.padding = .init()
        group.borderThickness = .init()
        return AnyWidget(group).concreteWidget(for: Backend.self)
        #else
        let group = NSView()
        let nativeChild: NSView = AnyWidget(children.widgets(for: backend)[0]).into()
        group.addSubview(nativeChild)
        group.setAccessibilityElement(true)
        group.setAccessibilityRole(.group)
        group.setAccessibilityChildren([])
        return AnyWidget(group).concreteWidget(for: Backend.self)
        #endif
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        proposedSize: ProposedViewSize, environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        let child = children.requiring(MinerCardSingleChild<Content>.self)
        let result = child.node.computeLayout(with: content, proposedSize: proposedSize, environment: environment)
        return ViewLayoutResult(size: result.size, childResults: [result])
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        layout: ViewLayoutResult, environment: EnvironmentValues, backend: Backend
    ) {
        let child = children.requiring(MinerCardSingleChild<Content>.self)
        _ = child.node.commit()
        backend.setSize(of: widget, to: layout.size.vector)
        #if os(Windows)
        let group: WinUI.ContentControl = AnyWidget(widget).into()
        let root: WinUI.FrameworkElement = child.node.widget.into()
        AutomationProperties.setName(group, names(in: root, remaining: 96).joined(separator: ", "))
        AutomationProperties.setHelpText(group, hint)
        AutomationProperties.setAccessibilityView(group, .content)
        #else
        let group: NSView = AnyWidget(widget).into()
        let root: NSView = child.node.widget.into()
        root.setFrameOrigin(.zero)
        group.setAccessibilityLabel(names(in: root, remaining: 96).joined(separator: ", "))
        group.setAccessibilityHelp(hint)
        #endif
    }

    #if os(Windows)
    private func names(in view: WinUI.FrameworkElement, remaining: Int) -> [String] {
        guard remaining > 0 else { return [] }
        if AutomationProperties.getItemType(view) == "hashfleet.minerCard.decoration" {
            hideNativeSubtree(view, remaining: remaining)
            return []
        }
        let name = AutomationProperties.getName(view)
        AutomationProperties.setAccessibilityView(view, .raw)
        if view is WinUI.TextBlock { return name.isEmpty ? [] : [name] }
        if let content = view as? WinUI.ContentControl {
            if !name.isEmpty { return [name] }
            if let child = content.content as? WinUI.FrameworkElement { return names(in: child, remaining: remaining - 1) }
        }
        if let panel = view as? WinUI.Panel {
            return (0..<panel.children.size).flatMap { index -> [String] in
                guard let child = panel.children.getAt(index) as? WinUI.FrameworkElement else { return [] }
                return names(in: child, remaining: remaining - 1)
            }
        }
        if let border = view as? WinUI.Border, let child = border.child as? WinUI.FrameworkElement {
            return names(in: child, remaining: remaining - 1)
        }
        return []
    }

    private func hideNativeSubtree(_ view: WinUI.FrameworkElement, remaining: Int) {
        guard remaining > 0 else { return }
        AutomationProperties.setAccessibilityView(view, .raw)
        if let panel = view as? WinUI.Panel {
            for index in 0..<panel.children.size {
                if let child = panel.children.getAt(index) as? WinUI.FrameworkElement {
                    hideNativeSubtree(child, remaining: remaining - 1)
                }
            }
        } else if let content = view as? WinUI.ContentControl,
                  let child = content.content as? WinUI.FrameworkElement {
            hideNativeSubtree(child, remaining: remaining - 1)
        } else if let border = view as? WinUI.Border, let child = border.child as? WinUI.FrameworkElement {
            hideNativeSubtree(child, remaining: remaining - 1)
        }
    }
    #else
    private func names(in view: NSView, remaining: Int) -> [String] {
        guard remaining > 0, view.accessibilityIdentifier() != "hashfleet.minerCard.decoration" else { return [] }
        if let text = view as? NSTextField {
            let name = text.accessibilityLabel() ?? text.stringValue
            return name.isEmpty ? [] : [name]
        }
        if view.isAccessibilityElement(), let name = view.accessibilityLabel(), !name.isEmpty { return [name] }
        return view.subviews.flatMap { names(in: $0, remaining: remaining - 1) }
    }
    #endif
}

@MainActor private final class MinerCardSingleChild<Content: View>: ViewGraphNodeChildren {
    let node: AnyViewGraphNode<Content>
    init(node: AnyViewGraphNode<Content>) { self.node = node }
    var widgets: [AnyWidget] { [node.widget] }
    var erasedNodes: [ErasedViewGraphNode] { [.init(wrapping: node)] }
}

/// The exact six-point first-text-baseline pair, measured from the actual native fields.
struct DesktopMinerCardBaseline<Value: View, Unit: View>: View {
    let value: Value
    let unit: Unit
    let spacing: Double
    let body = EmptyView()

    func children<Backend: BaseAppBackend>(
        backend: Backend,
        snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren {
        MinerCardPair(value: AnyViewGraphNode(for: value, backend: backend, environment: environment),
                      unit: AnyViewGraphNode(for: unit, backend: backend, environment: environment))
    }

    func asWidget<Backend: BaseAppBackend>(_ children: any ViewGraphNodeChildren, backend: Backend) -> Backend.Widget {
        let container = backend.createContainer()
        for (index, child) in children.widgets(for: backend).enumerated() {
            backend.insert(child, into: container, at: index)
        }
        return container
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        proposedSize: ProposedViewSize, environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        let pair = children.requiring(MinerCardPair<Value, Unit>.self)
        let a = pair.value.computeLayout(with: value, proposedSize: .init(nil, nil), environment: environment)
        let b = pair.unit.computeLayout(with: unit, proposedSize: .init(nil, nil), environment: environment)
        let ba = baseline(pair.value.widget, height: a.size.height)
        let bb = baseline(pair.unit.widget, height: b.size.height)
        let line = max(ba, bb)
        pair.valueOrigin = SIMD2(0, LayoutSystem.roundSize(line - ba))
        pair.unitOrigin = SIMD2(LayoutSystem.roundSize(a.size.width + spacing), LayoutSystem.roundSize(line - bb))
        return ViewLayoutResult(size: ViewSize(a.size.width + spacing + b.size.width,
            line + max(a.size.height - ba, b.size.height - bb)), childResults: [a, b])
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        layout: ViewLayoutResult, environment: EnvironmentValues, backend: Backend
    ) {
        let pair = children.requiring(MinerCardPair<Value, Unit>.self)
        _ = pair.value.commit()
        _ = pair.unit.commit()
        backend.setPosition(ofChildAt: 0, in: widget, to: pair.valueOrigin)
        backend.setPosition(ofChildAt: 1, in: widget, to: pair.unitOrigin)
        backend.setSize(of: widget, to: layout.size.vector)
    }

    private func baseline(_ widget: AnyWidget, height: Double) -> Double {
        #if os(Windows)
        func find(_ view: WinUI.FrameworkElement, remaining: Int) -> WinUI.TextBlock? {
            guard remaining > 0 else { return nil }
            if let field = view as? WinUI.TextBlock { return field }
            guard let panel = view as? WinUI.Panel else { return nil }
            for index in 0..<panel.children.size {
                if let child = panel.children.getAt(index) as? WinUI.FrameworkElement,
                   let field = find(child, remaining: remaining - 1) { return field }
            }
            return nil
        }
        let offset = find(widget.into(), remaining: 24)?.baselineOffset ?? .nan
        return offset.isFinite && offset > 0 ? min(height, offset) : height * 0.8
        #else
        func find(_ view: NSView, remaining: Int) -> NSTextField? {
            guard remaining > 0 else { return nil }
            if let field = view as? NSTextField { return field }
            return view.subviews.lazy.compactMap { find($0, remaining: remaining - 1) }.first
        }
        guard let font = find(widget.into(), remaining: 24)?.font else { return height }
        return max(0, min(height, height + font.descender))
        #endif
    }
}

@MainActor private final class MinerCardPair<Value: View, Unit: View>: ViewGraphNodeChildren {
    let value: AnyViewGraphNode<Value>
    let unit: AnyViewGraphNode<Unit>
    var valueOrigin = SIMD2<Int>.zero
    var unitOrigin = SIMD2<Int>.zero
    init(value: AnyViewGraphNode<Value>, unit: AnyViewGraphNode<Unit>) { self.value = value; self.unit = unit }
    var widgets: [AnyWidget] { [value.widget, unit.widget] }
    var erasedNodes: [ErasedViewGraphNode] { [.init(wrapping: value), .init(wrapping: unit)] }
}

/// Original-size skeleton with bounded native sweep, stopped on unload and Reduce Motion.
struct DesktopMinerCardLoading: View {
    let width: Double
    let height: Double
    let cornerRadius: Double
    let label: String
    let tint: SwiftCrossUI.Color
    #if os(Windows)
    let body = EmptyView()
    func asWidget<Backend: BaseAppBackend>(_ children: any ViewGraphNodeChildren, backend: Backend) -> Backend.Widget {
        let control = MinerCardLoadingSweep()
        control.configure()
        return AnyWidget(control).concreteWidget(for: Backend.self)
    }
    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        proposedSize: ProposedViewSize, environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        .leafView(size: ViewSize(min(width, proposedSize.width ?? width), height.rounded(.up)))
    }
    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren,
        layout: ViewLayoutResult, environment: EnvironmentValues, backend: Backend
    ) {
        let control: MinerCardLoadingSweep = AnyWidget(widget).into()
        control.update(size: layout.size, radius: cornerRadius, label: label, color: tint.resolve(in: environment))
        backend.setSize(of: widget, to: layout.size.vector)
    }
    #else
    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius).fill(tint).frame(width: width, height: height)
            .inspect([.onCreate, .afterUpdate]) { (view: NSView) in
                view.setAccessibilityElement(true)
                view.setAccessibilityRole(.staticText)
                view.setAccessibilityLabel(label)
            }
    }
    #endif
}

#if os(Windows)
@MainActor private final class MinerCardLoadingSweep: WinUI.ContentControl {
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

    func update(size: ViewSize, radius: Double, label: String, color: SwiftCrossUI.Color.Resolved) {
        AutomationProperties.setName(self, label)
        func byte(_ value: Float) -> UInt8 { UInt8((min(1, max(0, value)) * 255).rounded()) }
        block.fill = WinUI.SolidColorBrush(UWP.Color(a: byte(color.opacity), r: byte(color.red),
                                                   g: byte(color.green), b: byte(color.blue)))
        block.radiusX = radius
        block.radiusY = radius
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
              dimensions.width > 0, dimensions.height > 0 else { stopMotion(); return }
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
