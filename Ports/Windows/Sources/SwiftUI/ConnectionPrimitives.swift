import WinUI

public enum FontDesign { case monospaced }

public extension Element {
    func fleetFont(_ size: FontSize, design: FontDesign) -> Element {
        switch design {
        case .monospaced: return fleetFont(size).monospacedDigit()
        }
    }

    func fleetNumericUpdate(_ value: String, reduceMotion: Bool) -> Element {
        precondition(reduceMotion, "Animated numeric transitions are not available on this snapshot page")
        AutomationProperties.setName(native, value)
        return self
    }
}

public func FleetSensitiveValue(title: String, value _: String, identifier: String) -> Element {
    FleetReadingRow(title, value: "Hidden").accessibilityIdentifier(identifier)
}

public func ForEach<Item, ID: Hashable>(_ items: [Item], id: KeyPath<Item, ID>,
                                        @Children content: (Item) -> [FrameworkElement]) -> Element {
    let column = StackPanel()
    column.spacing = 4
    for item in items {
        let row = StackPanel()
        AutomationProperties.setPositionInSet(row, Int32(column.children.size + 1))
        AutomationProperties.setSizeOfSet(row, Int32(items.count))
        for child in content(item) { row.children.append(child) }
        column.children.append(row)
    }
    return Element(column)
}

public func Spacer() -> Element { Element(Border()) }

public func HStack(@Children content: () -> [FrameworkElement]) -> Element {
    let cells = content()
    precondition(cells.count == 3 && cells[1] is Border, "Expected message, spacer, count")
    let grid = Grid()
    grid.columnSpacing = 6
    for (index, cell) in cells.enumerated() {
        let column = ColumnDefinition()
        if index != 0 { column.width = .init(value: 1, gridUnitType: .auto) }
        grid.columnDefinitions.append(column)
        grid.children.append(cell)
        Grid.setColumn(cell, Int32(index))
    }
    return Element(grid)
}
