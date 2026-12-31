import WinUI

public enum FontDesign { case monospaced }

public extension View where Body == Element {
    func fleetFont(_ size: FontSize, design: FontDesign) -> Element {
        switch design {
        case .monospaced: return fleetFont(size).monospacedDigit()
        }
    }

    func fleetNumericUpdate(_ value: String, reduceMotion: Bool) -> Element {
        precondition(reduceMotion, "Animated numeric transitions are not available on this snapshot page")
        AutomationProperties.setName(native, value)
        return body
    }
}

public struct FleetSensitiveValue: View {
    public let body: Element

    public init(title: String, value _: String, identifier: String) {
        body = FleetReadingRow(title, value: "Hidden").accessibilityIdentifier(identifier)
    }
}

public struct ForEach: View {
    public let body: Element

    public init<Item, ID: Hashable>(_ items: [Item], id: KeyPath<Item, ID>, @Children content: (Item) -> [FrameworkElement]) {
        let column = StackPanel()
        column.spacing = 4
        for item in items {
            let row = StackPanel()
            AutomationProperties.setPositionInSet(row, Int32(column.children.size + 1))
            AutomationProperties.setSizeOfSet(row, Int32(items.count))
            for child in content(item) { row.children.append(child) }
            column.children.append(row)
        }
        body = Element(column)
    }
}

public struct Spacer: View {
    public let body: Element

    public init() {
        body = Element(Border())
    }
}

public struct HStack: View {
    public let body: Element

    public init(@Children content: () -> [FrameworkElement]) {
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
        body = Element(grid)
    }
}
