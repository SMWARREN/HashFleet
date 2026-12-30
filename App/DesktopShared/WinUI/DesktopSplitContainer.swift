@_spi(Backends) import SwiftCrossUI

#if os(Windows)
import WinUI
#elseif os(macOS)
import AppKit
#endif

/// A split primitive for the pinned renderer, which lacks a resizable, bindable WinUI split.
/// Both panes have stable nodes. Hiding a pane removes it from drawing and focus, not from state.
struct DesktopSplitContainer<Sidebar: View, Detail: View>: View {
    let isSidebarVisible: Bool
    @SwiftCrossUI.Binding var sidebarWidth: Double
    let sidebar: Sidebar
    let detail: Detail
    let body = EmptyView()

    func children<Backend: BaseAppBackend>(
        backend: Backend,
        snapshots: [ViewGraphSnapshotter.NodeSnapshot]?,
        environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren {
        let sidebarNode = AnyViewGraphNode(for: sidebar, backend: backend, environment: environment)
        let detailNode = AnyViewGraphNode(for: detail, backend: backend, environment: environment)
        let divider = AnyViewGraphNode(for: FleetTheme.separator, backend: backend, environment: environment)
        let root = backend.createContainer()
        let sidebarPane = backend.createContainer()
        let detailPane = backend.createContainer()
        backend.insert(sidebarNode.widget.into(), into: sidebarPane, at: 0)
        backend.insert(detailNode.widget.into(), into: detailPane, at: 0)
        backend.insert(sidebarPane, into: root, at: 0)
        backend.insert(detailPane, into: root, at: 1)
        backend.insert(divider.widget.into(), into: root, at: 2)
        return SplitChildren(
            sidebar: sidebarNode, detail: detailNode, root: AnyWidget(root),
            sidebarPane: AnyWidget(sidebarPane), detailPane: AnyWidget(detailPane), divider: divider
        )
    }

    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren,
        backend: Backend
    ) -> Backend.Widget {
        let children = children.requiring(SplitChildren<Sidebar, Detail>.self)
        #if os(Windows)
        let root: WinUI.Canvas = children.root.into()
        let handle = DesktopSplitResizeHandle(relativeTo: root)
        root.children.append(handle)
        children.handle = handle
        #endif
        return children.root.into()
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget,
        children: any ViewGraphNodeChildren,
        proposedSize: ProposedViewSize,
        environment: EnvironmentValues,
        backend: Backend
    ) -> ViewLayoutResult {
        let children = children.requiring(SplitChildren<Sidebar, Detail>.self)
        let proposedWidth = proposedSize.width.flatMap { $0.isFinite ? max(0, $0) : nil }
        let proposedHeight = proposedSize.height.flatMap { $0.isFinite ? max(0, $0) : nil }
        let preferred = Self.clampedSidebarWidth(sidebarWidth)
        let dividerWidth: Double = isSidebarVisible ? 1 : 0
        var width = isSidebarVisible ? preferred : 0
        func detailLayout(sidebarWidth: Double) -> ViewLayoutResult {
            children.detail.computeLayout(
                with: detail, proposedSize: ProposedViewSize(
                    proposedWidth.map { max(0, $0 - sidebarWidth - dividerWidth) }, proposedHeight
                ), environment: environment
            )
        }
        var detailResult = detailLayout(sidebarWidth: width)
        if isSidebarVisible, let proposedWidth {
            // Prefer narrowing the sidebar to clipping content that has a real minimum size.
            let fittingWidth = (proposedWidth - dividerWidth - detailResult.size.width).rounded(.down)
            let narrower = min(width, Self.clampedSidebarWidth(fittingWidth))
            if narrower < width {
                width = narrower
                detailResult = detailLayout(sidebarWidth: width)
            }
        }

        // Continue updating the hidden pane at a usable width so its state can be restored intact.
        let sidebarResult = children.sidebar.computeLayout(
            with: sidebar, proposedSize: ProposedViewSize(isSidebarVisible ? width : preferred, proposedHeight),
            environment: environment
        )
        let size = ViewSize(
            max(proposedWidth ?? 0, detailResult.size.width + width + dividerWidth),
            max(proposedHeight ?? 0, detailResult.size.height, isSidebarVisible ? sidebarResult.size.height : 0)
        )
        _ = children.divider.computeLayout(with: nil, proposedSize: ProposedViewSize(dividerWidth, size.height),
                                           environment: environment)
        return ViewLayoutResult(
            size: size,
            childResults: isSidebarVisible ? [sidebarResult, detailResult] : [detailResult]
        )
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget,
        children: any ViewGraphNodeChildren,
        layout: ViewLayoutResult,
        environment: EnvironmentValues,
        backend: Backend
    ) {
        let children = children.requiring(SplitChildren<Sidebar, Detail>.self)
        let size = layout.size.vector
        let width = isSidebarVisible ? Int(children.sidebar.lastProposedSize.width ?? 0) : 0
        let detailX = isSidebarVisible ? width + 1 : 0
        let sidebarPane: Backend.Widget = children.sidebarPane.into()
        let detailPane: Backend.Widget = children.detailPane.into()
        _ = children.sidebar.commit()
        _ = children.detail.commit()
        _ = children.divider.commit()

        backend.setSize(of: widget, to: size)
        backend.setPosition(ofChildAt: 0, in: widget, to: .zero)
        backend.setPosition(ofChildAt: 1, in: widget, to: SIMD2(detailX, 0))
        backend.setPosition(ofChildAt: 2, in: widget, to: SIMD2(width, 0))
        backend.setPosition(ofChildAt: 0, in: sidebarPane, to: .zero)
        backend.setPosition(ofChildAt: 0, in: detailPane, to: .zero)
        backend.setSize(of: sidebarPane, to: SIMD2(width, size.y))
        backend.setSize(of: detailPane, to: SIMD2(size.x - detailX, size.y))

        #if os(Windows)
        let nativeSidebar: WinUI.FrameworkElement = children.sidebarPane.into()
        let nativeDetail: WinUI.FrameworkElement = children.detailPane.into()
        let nativeDivider: WinUI.FrameworkElement = children.divider.widget.into()
        nativeSidebar.visibility = isSidebarVisible ? .visible : .collapsed
        nativeDivider.visibility = nativeSidebar.visibility
        nativeSidebar.clipToSplitBounds(width: width, height: size.y)
        nativeDetail.clipToSplitBounds(width: size.x - detailX, height: size.y)
        if let handle = children.handle {
            handle.update(width: Double(width), height: Double(size.y), visible: isSidebarVisible) {
                let newWidth = Self.clampedSidebarWidth($0)
                if sidebarWidth != newWidth { sidebarWidth = newWidth }
            }
        }
        #elseif os(macOS)
        // Offscreen compatibility tests only. The shipping Mac target uses NavigationSplitView.
        let nativeSidebar: NSView = children.sidebarPane.into()
        let nativeDetail: NSView = children.detailPane.into()
        let nativeDivider: NSView = children.divider.widget.into()
        nativeSidebar.isHidden = !isSidebarVisible
        nativeDivider.isHidden = !isSidebarVisible
        nativeSidebar.clipsToBounds = true
        nativeDetail.clipsToBounds = true
        #endif
    }

    private static func clampedSidebarWidth(_ proposed: Double) -> Double {
        guard !proposed.isNaN else { return Double(FleetSidebarWidth.ideal) }
        return min(Double(FleetSidebarWidth.maximum), max(Double(FleetSidebarWidth.minimum), proposed.rounded()))
    }
}

@MainActor
private final class SplitChildren<Sidebar: View, Detail: View>: ViewGraphNodeChildren {
    let sidebar: AnyViewGraphNode<Sidebar>
    let detail: AnyViewGraphNode<Detail>
    let root: AnyWidget
    let sidebarPane: AnyWidget
    let detailPane: AnyWidget
    let divider: AnyViewGraphNode<Color>
    #if os(Windows)
    var handle: DesktopSplitResizeHandle?
    #endif

    var widgets: [AnyWidget] { [sidebar.widget, detail.widget, divider.widget] }
    var erasedNodes: [ErasedViewGraphNode] { [.init(wrapping: sidebar), .init(wrapping: detail), .init(wrapping: divider)] }

    init(sidebar: AnyViewGraphNode<Sidebar>, detail: AnyViewGraphNode<Detail>, root: AnyWidget,
         sidebarPane: AnyWidget, detailPane: AnyWidget, divider: AnyViewGraphNode<Color>) {
        self.sidebar = sidebar
        self.detail = detail
        self.root = root
        self.sidebarPane = sidebarPane
        self.detailPane = detailPane
        self.divider = divider
    }
}
