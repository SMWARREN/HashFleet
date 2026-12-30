import WinUI

// Use a single control tree at every width so resizing does not lose keyboard focus.
public func readingLayout(_ first: FrameworkElement, _ second: FrameworkElement,
                          sidebar: Bool = false) -> Grid {
    let grid = Grid()
    grid.columnSpacing = sidebar ? 16 : 10
    grid.rowSpacing = sidebar ? 14 : 2
    for child in [first, second] {
        child.verticalAlignment = .top
        grid.children.append(child)
    }
    func update(_ host: Grid) {
        let wide = host.actualWidth >= (sidebar ? 594 : 340) && !DynamicTypeSize().isAccessibilitySize
        guard host.columnDefinitions.size != (wide ? 2 : 1) else { return }
        host.columnDefinitions.clear()
        host.rowDefinitions.clear()
        let left = ColumnDefinition()
        if wide && sidebar { left.width = .init(value: 228, gridUnitType: .pixel) }
        host.columnDefinitions.append(left)
        if wide { host.columnDefinitions.append(ColumnDefinition()) }
        for _ in 0..<(wide ? 1 : 2) {
            let row = RowDefinition()
            row.height = .init(value: 1, gridUnitType: .auto)
            host.rowDefinitions.append(row)
        }
        Grid.setColumn(second, wide ? 1 : 0)
        Grid.setRow(second, wide ? 0 : 1)
        if let text = second as? TextBlock { text.textAlignment = wide ? .right : .left }
    }
    update(grid)
    grid.sizeChanged.addHandler { [weak grid] _, _ in
        if let grid { update(grid) }
    }
    return grid
}

public struct FleetReadingRow: View {
    public let body: Element

    public init(_ label: String, value: String) {
        let title = Text(label).fleetFont(.subheadline).foregroundStyle(.secondary)
        let detail = Text(value).fleetFont(.subheadline)
        let row = readingLayout(title.native, detail.native)
        AutomationProperties.setName(row, "\(label): \(value)")
        body = Element(row)
    }
}
