import WinUI

public struct FleetMinerDetailGrid: View {
    public let body: Element

    public init(maximumColumns: Int, minimumColumnWidth: Double, spacing: Double,
                @Children content: () -> [FrameworkElement]) {
        let grid = Grid()
        grid.columnSpacing = spacing
        grid.rowSpacing = spacing
        let cells = content()
        for cell in cells { grid.children.append(cell) }
        // Keep only the definition collections, not a weak Swift projection of
        // the XAML grid. The native tree can outlive that projection.
        let definitions = grid.columnDefinitions
        let rows = grid.rowDefinitions
        func arrange(width: Double) {
            guard let definitions, let rows else { return }
            let columns = min(maximumColumns, max(1, Int((width + spacing) / (minimumColumnWidth + spacing))))
            guard definitions.size != columns else { return }
            definitions.clear()
            rows.clear()
            for _ in 0..<columns { definitions.append(ColumnDefinition()) }
            for (index, cell) in cells.enumerated() {
                if index.isMultiple(of: columns) {
                    let row = RowDefinition()
                    row.height = .init(value: 1, gridUnitType: .auto)
                    rows.append(row)
                }
                Grid.setRow(cell, Int32(index / columns))
                Grid.setColumn(cell, Int32(index % columns))
            }
        }
        arrange(width: 0)
        grid.sizeChanged.addHandler { _, args in
            if let args { arrange(width: Double(args.newSize.width)) }
        }
        body = Element(grid)
    }
}
