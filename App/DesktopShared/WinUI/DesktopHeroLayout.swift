import Foundation
@_spi(Backends) import SwiftCrossUI

#if os(Windows)
import WinUI
#else
import AppKit
#endif

/// Native equivalent of SwiftUI's firstTextBaseline row. Its two children are the
/// existing value and unit, and the same children can be used by the vertical fallback.
struct DesktopHeroBaseline<Value: View, Unit: View>: View {
    let value: Value
    let unit: Unit
    let body = EmptyView()

    func children<Backend: BaseAppBackend>(
        backend: Backend, snapshots: [ViewGraphSnapshotter.NodeSnapshot]?, environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren {
        BaselineChildren(
            value: AnyViewGraphNode(for: value, backend: backend, environment: environment),
            unit: AnyViewGraphNode(for: unit, backend: backend, environment: environment)
        )
    }

    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren, backend: Backend
    ) -> Backend.Widget {
        let container = backend.createContainer()
        for (index, child) in children.widgets(for: backend).enumerated() {
            backend.insert(child, into: container, at: index)
        }
        return container
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, proposedSize: ProposedViewSize,
        environment: EnvironmentValues, backend: Backend
    ) -> ViewLayoutResult {
        let storage = children.requiring(BaselineChildren<Value, Unit>.self)
        let first = storage.value.computeLayout(with: value, proposedSize: ProposedViewSize(nil, nil),
                                                environment: environment)
        let second = storage.unit.computeLayout(with: unit, proposedSize: ProposedViewSize(nil, nil),
                                                environment: environment)
        let firstBaseline = baseline(storage.value.widget, height: first.size.height)
        let secondBaseline = second.size == .zero ? firstBaseline : baseline(storage.unit.widget, height: second.size.height)
        let line = max(firstBaseline, secondBaseline)
        storage.valueOrigin = SIMD2(0, LayoutSystem.roundSize(line - firstBaseline))
        let unitX = first.size.width + (second.size == .zero ? 0 : 8)
        storage.unitOrigin = SIMD2(LayoutSystem.roundSize(unitX), LayoutSystem.roundSize(line - secondBaseline))
        return ViewLayoutResult(
            size: ViewSize(unitX + second.size.width,
                           line + max(first.size.height - firstBaseline, second.size.height - secondBaseline)),
            childResults: [first, second]
        )
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget, children: any ViewGraphNodeChildren, layout: ViewLayoutResult,
        environment: EnvironmentValues, backend: Backend
    ) {
        let storage = children.requiring(BaselineChildren<Value, Unit>.self)
        _ = storage.value.commit()
        _ = storage.unit.commit()
        backend.setPosition(ofChildAt: 0, in: widget, to: storage.valueOrigin)
        backend.setPosition(ofChildAt: 1, in: widget, to: storage.unitOrigin)
        backend.setSize(of: widget, to: layout.size.vector)
    }

    private func baseline(_ widget: AnyWidget, height: Double) -> Double {
        #if os(Windows)
        func find(_ element: WinUI.FrameworkElement, remaining: Int) -> WinUI.TextBlock? {
            guard remaining > 0 else { return nil }
            if let text = element as? WinUI.TextBlock { return text }
            guard let panel = element as? WinUI.Panel else { return nil }
            for i in 0..<panel.children.size {
                if let child = panel.children.getAt(i) as? WinUI.FrameworkElement,
                   let text = find(child, remaining: remaining - 1) { return text }
            }
            return nil
        }
        let text = find(widget.into(), remaining: 12)
        let offset = text?.baselineOffset ?? height
        // A not-yet-arranged TextBlock can return NaN; use its measured line box.
        return offset.isFinite && offset > 0 ? min(height, offset) : height * 0.80
        #else
        func find(_ view: NSView, remaining: Int) -> NSTextField? {
            guard remaining > 0 else { return nil }
            if let field = view as? NSTextField { return field }
            return view.subviews.lazy.compactMap { find($0, remaining: remaining - 1) }.first
        }
        guard let font = find(widget.into(), remaining: 12)?.font else { return height }
        return max(0, min(height, height + font.descender))
        #endif
    }
}

@MainActor
private final class BaselineChildren<Value: View, Unit: View>: ViewGraphNodeChildren {
    let value: AnyViewGraphNode<Value>
    let unit: AnyViewGraphNode<Unit>
    var valueOrigin = SIMD2<Int>.zero
    var unitOrigin = SIMD2<Int>.zero

    var widgets: [AnyWidget] { [value.widget, unit.widget] }
    var erasedNodes: [ErasedViewGraphNode] { [.init(wrapping: value), .init(wrapping: unit)] }

    init(value: AnyViewGraphNode<Value>, unit: AnyViewGraphNode<Unit>) {
        self.value = value
        self.unit = unit
    }
}

struct DesktopHeroStatusIcon: View {
    let symbol: String
    @Environment(\.foregroundColor) private var foreground
    @Environment(\.desktopTextScale) private var scale

    var body: some View {
        Glyph(symbol: symbol)
            .fill(foreground ?? FleetTheme.secondary)
            .frame(width: 12.0 * min(2, scale), height: 12.0 * min(2, scale))
            .desktopDecorativeArtwork()
    }

    private struct Glyph: SwiftCrossUI.Shape {
        let symbol: String
        func path(in rect: SwiftCrossUI.Path.Rect) -> SwiftCrossUI.Path {
            func point(_ x: Double, _ y: Double) -> SIMD2<Double> {
                SIMD2(rect.x + rect.width * x / 12, rect.y + rect.height * y / 12)
            }
            func sparkle(_ path: SwiftCrossUI.Path, x: Double, y: Double, size: Double) -> SwiftCrossUI.Path {
                path.move(to: point(x, y - size))
                    .addQuadCurve(control: point(x + size * 0.15, y - size * 0.15), to: point(x + size, y))
                    .addQuadCurve(control: point(x + size * 0.15, y + size * 0.15), to: point(x, y + size))
                    .addQuadCurve(control: point(x - size * 0.15, y + size * 0.15), to: point(x - size, y))
                    .addQuadCurve(control: point(x - size * 0.15, y - size * 0.15), to: point(x, y - size))
            }
            switch symbol {
            case "sparkles":
                return sparkle(sparkle(sparkle(.init(), x: 7.5, y: 7.2, size: 4.3), x: 2.5, y: 2.5, size: 2.3),
                               x: 2.3, y: 8.6, size: 1.4)
            case "bolt":
                return SwiftCrossUI.Path().move(to: point(7.1, 0.5)).addLine(to: point(2, 7.1))
                    .addLine(to: point(5.4, 7.1)).addLine(to: point(4.6, 11.5))
                    .addLine(to: point(10, 4.9)).addLine(to: point(6.6, 4.9)).addLine(to: point(7.1, 0.5))
            default:
                return [(3.2, 3.2), (8.8, 3.2), (3.2, 8.8), (8.8, 8.8)].reduce(.init()) { path, coordinates in
                    path.addCircle(center: point(coordinates.0, coordinates.1), radius: min(rect.width, rect.height) * 0.16)
                }
            }
        }
    }
}
