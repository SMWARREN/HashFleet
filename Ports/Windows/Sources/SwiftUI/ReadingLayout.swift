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
    let definitions = grid.columnDefinitions
    let rows = grid.rowDefinitions
    func update(_ width: Double) {
        guard let definitions, let rows else { return }
        let wide = width >= (sidebar ? 594 : 340) && !DynamicTypeSize().isAccessibilitySize
        guard definitions.size != (wide ? 2 : 1) else { return }
        definitions.clear()
        rows.clear()
        let left = ColumnDefinition()
        if wide && sidebar { left.width = .init(value: 228, gridUnitType: .pixel) }
        definitions.append(left)
        if wide { definitions.append(ColumnDefinition()) }
        for _ in 0..<(wide ? 1 : 2) {
            let row = RowDefinition()
            row.height = .init(value: 1, gridUnitType: .auto)
            rows.append(row)
        }
        Grid.setColumn(second, wide ? 1 : 0)
        Grid.setRow(second, wide ? 0 : 1)
        if let text = second as? TextBlock { text.textAlignment = wide ? .right : .left }
    }
    update(0)
    grid.sizeChanged.addHandler { _, args in
        if let args { update(Double(args.newSize.width)) }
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
