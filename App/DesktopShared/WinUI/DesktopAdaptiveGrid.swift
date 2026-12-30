@_spi(Backends) import SwiftCrossUI

extension EnvironmentValues {
    // The AppKit compatibility harness can exercise the same column transition offscreen.
    @Entry var desktopTextScale: Double = 1
    @Entry var desktopReduceMotion = false
}

/// A wrapping, intrinsic-height grid for the pinned renderer, which has no LazyVGrid.
/// Cell nodes keep their identity when columns or order change.
struct DesktopAdaptiveGrid<Item: Identifiable, Cell: View>: View {
    let items: [Item]
    /// Nil when the caller has already selected a fitting, text-adaptive column count.
    let minimumWidth: Double?
    let columnSpacing: Double
    let rowSpacing: Double
    let maximumColumns: Int?
    /// An intrinsic navigation rail alongside a flexible pane. Ignored when stacked.
    let leadingPaneWidth: Double?
    /// Short labels can share a row even at large text sizes if each cell has room.
    let scalesMinimumWidth: Bool
    let cell: (Item) -> Cell

    @Environment(\.desktopTextScale) private var textScale
    #if os(Windows)
    @State private var reportedTextScale: Double?
    #endif

    let body = EmptyView()

    init(_ items: [Item], minimumWidth: Double?, columnSpacing: Double, rowSpacing: Double,
         maximumColumns: Int? = nil, scalesMinimumWidth: Bool = false,
         leadingPaneWidth: Double? = nil,
         @ViewBuilder cell: @escaping (Item) -> Cell) {
        self.items = items
        self.minimumWidth = minimumWidth
        self.columnSpacing = columnSpacing
        self.rowSpacing = rowSpacing
        self.maximumColumns = maximumColumns
        self.leadingPaneWidth = leadingPaneWidth
        self.scalesMinimumWidth = scalesMinimumWidth
        self.cell = cell
    }

    func children<Backend: BaseAppBackend>(
        backend: Backend,
        snapshots: [ViewGraphSnapshotter.NodeSnapshot]?,
        environment: EnvironmentValues
    ) -> any ViewGraphNodeChildren {
        DesktopGridChildren<Item.ID, Cell>()
    }

    func asWidget<Backend: BaseAppBackend>(
        _ children: any ViewGraphNodeChildren,
        backend: Backend
    ) -> Backend.Widget {
        let container = backend.createContainer()
        #if os(Windows)
        let storage = children.requiring(DesktopGridChildren<Item.ID, Cell>.self)
        if minimumWidth != nil {
            let scale = $reportedTextScale
            storage.textScaleObserver = DesktopTextScaleObserver { value in
                if scale.wrappedValue != value { scale.wrappedValue = value }
            }
        }
        #endif
        return container
    }

    func computeLayout<Backend: BaseAppBackend>(
        _ widget: Backend.Widget,
        children: any ViewGraphNodeChildren,
        proposedSize: ProposedViewSize,
        environment: EnvironmentValues,
        backend: Backend
    ) -> ViewLayoutResult {
        let storage = children.requiring(DesktopGridChildren<Item.ID, Cell>.self)
        storage.positions = []
        guard !items.isEmpty else { return ViewLayoutResult(size: .zero, childResults: []) }
        let width = proposedSize.width.flatMap { $0.isFinite ? max(0, $0) : nil } ?? (minimumWidth ?? 0)
        #if os(Windows)
        let scale = reportedTextScale ?? storage.textScaleObserver?.currentScale ?? textScale
        #else
        let scale = textScale
        #endif
        let fittingColumns = if let minimumWidth {
            if scalesMinimumWidth {
                max(1, ((width + columnSpacing) / (minimumWidth * max(1, scale) + columnSpacing)).rounded(.down))
            } else if scale >= FleetTypography.expandedTextScale {
                1.0
            } else {
                max(1, ((width + columnSpacing) / (minimumWidth + columnSpacing)).rounded(.down))
            }
        } else {
            Double(items.count)
        }
        let columnCapacity = maximumColumns.map { min(fittingColumns, Double(max(1, $0))) } ?? fittingColumns
        let columns = Int(min(Double(items.count), columnCapacity))
        let cellWidth = max(0, ((width + columnSpacing) / columnCapacity - columnSpacing).rounded(.down))

        let rail = columns == 2 && items.count == 2 ? leadingPaneWidth : nil
        var results: [ViewLayoutResult] = []
        var y = 0.0
        var rowHeight = 0.0
        for (index, item) in items.enumerated() {
            let column = index % columns
            if column == 0, index != 0 {
                y += rowHeight + rowSpacing
                rowHeight = 0
            }
            let content = cell(item)
            let node = storage.nodes[item.id] ?? AnyViewGraphNode(for: content, backend: backend,
                                                                  environment: environment)
            storage.nodes[item.id] = node
            let paneWidth = rail.map { column == 0 ? $0 : max(0, width - $0 - columnSpacing) } ?? cellWidth
            let result = node.computeLayout(with: content, proposedSize: ProposedViewSize(paneWidth, nil),
                                            environment: environment)
            results.append(result)
            rowHeight = max(rowHeight, result.size.height.rounded(.up))
            let x = Double(column) * ((rail ?? cellWidth) + columnSpacing)
            storage.positions.append((item.id, SIMD2(LayoutSystem.roundSize(x), LayoutSystem.roundSize(y))))
        }
        return ViewLayoutResult(size: ViewSize(width, y + rowHeight), childResults: results)
    }

    func commit<Backend: BaseAppBackend>(
        _ widget: Backend.Widget,
        children: any ViewGraphNodeChildren,
        layout: ViewLayoutResult,
        environment: EnvironmentValues,
        backend: Backend
    ) {
        let storage = children.requiring(DesktopGridChildren<Item.ID, Cell>.self)
        let ids = Set(storage.positions.map(\.id))
        for index in storage.mounted.indices.reversed() where !ids.contains(storage.mounted[index]) {
            backend.remove(childAt: index, from: widget)
            storage.mounted.remove(at: index)
        }
        storage.nodes = storage.nodes.filter { ids.contains($0.key) }
        for (index, placement) in storage.positions.enumerated() {
            guard let node = storage.nodes[placement.id] else { continue }
            if index >= storage.mounted.count || storage.mounted[index] != placement.id {
                if let oldIndex = storage.mounted.firstIndex(of: placement.id) {
                    backend.swap(childAt: index, withChildAt: oldIndex, in: widget)
                    storage.mounted.swapAt(index, oldIndex)
                } else {
                    backend.insert(node.widget.into(), into: widget, at: index)
                    storage.mounted.insert(placement.id, at: index)
                }
            }
            _ = node.commit()
            backend.setPosition(ofChildAt: index, in: widget, to: placement.origin)
        }
        backend.setSize(of: widget, to: layout.size.vector)
    }
}

@MainActor
private final class DesktopGridChildren<ID: Hashable, Cell: View>: ViewGraphNodeChildren {
    var nodes: [ID: AnyViewGraphNode<Cell>] = [:]
    var mounted: [ID] = []
    var positions: [(id: ID, origin: SIMD2<Int>)] = []

    var widgets: [AnyWidget] { mounted.compactMap { nodes[$0]?.widget } }
    var erasedNodes: [ErasedViewGraphNode] { mounted.compactMap { nodes[$0].map(ErasedViewGraphNode.init(wrapping:)) } }

    #if os(Windows)
    var textScaleObserver: DesktopTextScaleObserver?
    #endif
}
