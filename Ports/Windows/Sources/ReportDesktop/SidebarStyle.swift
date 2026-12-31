import ReportCore
import UWP
import WinUI

/// Windows chrome only. The icon column, destination mapping, colors and
/// device metrics are supplied by the staged Mac models in ReportCore.
struct SidebarStyle {
    let dark: Bool
    var surface: UInt32 { dark ? 0x192226 : 0xF5F5F5 }
    var ink: UInt32 { dark ? 0xF6F7F8 : 0x1D1D1F }
    var accent: UInt32 { dark ? 0xFFB42C : 0x955300 }
    var muted: UInt32 { dark ? 0xC2C9CC : 0x55585C }

    func brush(_ hex: UInt32, alpha: UInt8 = 255) -> SolidColorBrush {
        SolidColorBrush(UWP.Color(a: alpha, r: UInt8(hex >> 16), g: UInt8((hex >> 8) & 255), b: UInt8(hex & 255)))
    }

    func label(_ value: String, size: Double = 14, bold: Bool = false, secondary: Bool = false) -> TextBlock {
        let text = TextBlock()
        text.text = value
        text.fontSize = size
        text.fontWeight.weight = bold ? 600 : 400
        text.foreground = brush(secondary ? muted : ink)
        text.textTrimming = .characterEllipsis
        text.verticalAlignment = .center
        return text
    }

    func metric(_ value: String, secondary: Bool = false) -> TextBlock {
        let text = label(value, size: secondary ? 11 : 12, bold: !secondary, secondary: secondary)
        text.fontFamily = FontFamily("Consolas")
        text.textAlignment = .right
        return text
    }

    func glyph(_ value: String, size: Double = 15, tint: UInt32? = nil) -> TextBlock {
        let icon = label(value, size: size)
        icon.fontFamily = FontFamily("Segoe Fluent Icons")
        icon.isTextScaleFactorEnabled = false
        icon.horizontalAlignment = .center
        icon.foreground = brush(tint ?? ink)
        AutomationProperties.setAccessibilityView(icon, .raw)
        return icon
    }

    func tile(_ style: SidebarTile) -> Border {
        let square = Border()
        square.height = SidebarTile.width
        square.width = SidebarTile.width
        square.verticalAlignment = .center
        square.cornerRadius = .init(topLeft: 5, topRight: 5, bottomRight: 5, bottomLeft: 5)
        square.background = brush(style.rgb)
        square.child = glyph(style.glyph, size: 12, tint: 0xFFFFFF)
        return square
    }

    func dot(_ tint: UInt32) -> Border {
        let mark = Border()
        mark.width = 8
        mark.height = 8
        mark.cornerRadius = .init(topLeft: 4, topRight: 4, bottomRight: 4, bottomLeft: 4)
        mark.background = brush(tint)
        mark.verticalAlignment = .center
        mark.horizontalAlignment = .left
        mark.margin.left = 3
        return mark
    }

    /// Only the center column can shrink. Long names clip before the numbers.
    func row(_ main: FrameworkElement, leading: FrameworkElement? = nil, trailing: FrameworkElement? = nil) -> Grid {
        let grid = Grid()
        grid.columnSpacing = 8
        if let leading {
            let slot = ColumnDefinition()
            slot.width = .init(value: SidebarTile.width, gridUnitType: .pixel)
            grid.columnDefinitions.append(slot)
            grid.children.append(leading)
        }
        grid.columnDefinitions.append(ColumnDefinition())
        Grid.setColumn(main, leading == nil ? 0 : 1)
        grid.children.append(main)
        if let trailing {
            let end = ColumnDefinition()
            end.width = .init(value: 1, gridUnitType: .auto)
            grid.columnDefinitions.append(end)
            Grid.setColumn(trailing, leading == nil ? 1 : 2)
            grid.children.append(trailing)
        }
        return grid
    }

    func flat(_ button: WinUI.Button, content: FrameworkElement, active: Bool = false, height: Double = 39) {
        button.content = content
        button.minHeight = height
        button.horizontalContentAlignment = .stretch
        button.verticalContentAlignment = .center
        button.padding = .init(left: 10, top: 5, right: 10, bottom: 5)
        button.cornerRadius = .init(topLeft: 9, topRight: 9, bottomRight: 9, bottomLeft: 9)
        button.borderThickness = .init(left: 0, top: 0, right: 0, bottom: 0)
        button.background = active ? brush(dark ? 0x2B3539 : 0xE4E4E5) : brush(surface, alpha: 0)
    }

    func tool(_ button: WinUI.Button, _ symbol: String, title: String, color: UInt32? = nil) {
        flat(button, content: glyph(symbol, tint: color), height: 32)
        button.padding = .init(left: 4, top: 4, right: 4, bottom: 4)
        button.width = 32
        button.minWidth = 0
        AutomationProperties.setName(button, title)
        ToolTipService.setToolTip(button, title)
    }

    func heading(_ title: String, gap: Double = 12) -> TextBlock {
        let text = label(title, size: 11.5, bold: true)
        text.margin = .init(left: 2, top: gap, right: 0, bottom: 5)
        AutomationProperties.setHeadingLevel(text, .level1)
        return text
    }

    func summary(_ rate: String) -> Border {
        let pill = Border()
        pill.cornerRadius = .init(topLeft: 12, topRight: 12, bottomRight: 12, bottomLeft: 12)
        pill.padding = .init(left: 10, top: 4, right: 10, bottom: 4)
        pill.background = brush(dark ? 0x10181C : 0xF6F6F7)
        pill.verticalAlignment = .center
        pill.child = metric(rate)
        AutomationProperties.setAutomationId(pill, "fleet.summary.rate")
        return pill
    }
}
