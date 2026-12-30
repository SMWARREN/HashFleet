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
        func arrange(_ grid: Grid, width: Double) {
            let columns = min(maximumColumns, max(1, Int((width + spacing) / (minimumColumnWidth + spacing))))
            guard grid.columnDefinitions.size != columns else { return }
            grid.columnDefinitions.clear()
            grid.rowDefinitions.clear()
            for _ in 0..<columns { grid.columnDefinitions.append(ColumnDefinition()) }
            for (index, cell) in cells.enumerated() {
                if index.isMultiple(of: columns) {
                    let row = RowDefinition()
                    row.height = .init(value: 1, gridUnitType: .auto)
                    grid.rowDefinitions.append(row)
                }
                Grid.setRow(cell, Int32(index / columns))
                Grid.setColumn(cell, Int32(index % columns))
            }
        }
        arrange(grid, width: 0)
        grid.sizeChanged.addHandler { [weak grid] _, _ in
            if let grid { arrange(grid, width: grid.actualWidth) }
        }
        body = Element(grid)
    }
}
