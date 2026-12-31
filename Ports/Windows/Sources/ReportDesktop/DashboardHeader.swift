import Foundation
import ReportCore
import SwiftUI
import WindowsFoundation
import WinUI

extension SidebarStyle {
    func copyText(_ text: String, size: Double = 13, bold: Bool = false, secondary: Bool = false) -> TextBlock {
        let block = label(text, size: size, bold: bold, secondary: secondary)
        block.textWrapping = .wrap
        block.textTrimming = .none
        return block
    }

    func section(_ name: String, size: Double = 16) -> TextBlock {
        let text = copyText(name, size: size, bold: true)
        AutomationProperties.setHeadingLevel(text, .level2)
        return text
    }

    func card(_ content: FrameworkElement, inset: Double = 14) -> Border {
        let border = Border()
        border.padding = .init(left: inset, top: inset, right: inset, bottom: inset)
        border.cornerRadius = .init(topLeft: 18, topRight: 18, bottomRight: 18, bottomLeft: 18)
        border.background = brush(dark ? 0x12191C : 0xF6F6F7)
        border.borderThickness = .init(left: 1, top: 1, right: 1, bottom: 1)
        border.borderBrush = brush(ink, alpha: dark ? 27 : 12)
        border.child = content
        return border
    }

    func separator() -> Border {
        let line = Border()
        line.height = 1
        line.background = brush(ink, alpha: 32)
        return line
    }
}

extension MinerDashboard {
    func dashboardHeading(_ title: String, _ subtitle: String) -> Grid {
        let style = sidebarStyle
        let heading = StackPanel()
        let text = style.section(title, size: 29)
        AutomationProperties.setHeadingLevel(text, .level1)
        heading.children.append(text)
        let scope = style.copyText(subtitle, size: 14, bold: true)
        scope.foreground = style.brush(style.accent)
        heading.children.append(style.row(scope, leading: style.glyph(saved == nil ? "\u{E734}" : "\u{E9F5}", tint: style.accent)))
        let mode = saved == nil ? "Exit demo" : "Back to demo"
        let button = control(mode, "dashboard.mode") { owner in
            if owner.saved == nil { owner.openRoster() } else { owner.exitSavedFleet() }
        }
        style.flat(button, content: style.label(mode, size: 13, bold: true), active: true, height: 34)
        button.verticalAlignment = .center
        return style.row(heading, trailing: button)
    }

    func hero(_ rows: [DashboardMiner]) -> Border {
        let style = sidebarStyle
        let totals = estimate
        let details = StackPanel()
        details.spacing = 2
        let header = style.section(saved == nil ? "Sample fleet hashrate" : "Fleet hashrate")
        header.foreground = style.brush(style.accent)
        details.children.append(header)
        details.children.append(style.label("SHA-256", size: 12, bold: true, secondary: true))
        let rate = FleetReportSnapshot.formattedHashrate(totals.hashrate)
        let number = style.copyText(rate, size: totals.hashrate == nil ? 25 : 43, bold: true)
        AutomationProperties.setAutomationId(number, "dashboard.rate")
        details.children.append(number)
        let art = clusterArt()
        let summary = style.row(details, trailing: art)
        if let art {
            art.visibility = .collapsed
            _ = summary.sizeChanged.addHandler { [weak art, weak summary] _, _ in
                guard let summary else { return }
                art?.visibility = summary.actualWidth > 490 && !DynamicTypeSize().isAccessibilitySize ? .visible : .collapsed
            }
            navigationControls.append(contentsOf: [art, summary])
        }
        let stack = StackPanel()
        stack.spacing = 10
        stack.children.append(summary)
        stack.children.append(style.separator())
        let fresh = rows.filter { $0.reading.isCurrent }.count
        let count = saved == nil ? "\(rows.count) sample miners" : "\(fresh) of \(rows.count) fresh at capture"
        let power = FleetFormat.measurement(totals.watts, unit: "W", decimals: 1)
        let line = style.copyText("\(count)     ·     Power: \(power)", bold: true, secondary: true)
        stack.children.append(style.row(line, leading: style.glyph("\u{E945}", tint: style.accent)))
        let card = style.card(stack, inset: 17)
        card.borderBrush = style.brush(style.accent, alpha: 76)
        let wash = LinearGradientBrush()
        wash.endPoint = .init(x: 1, y: 0.22)
        for (offset, color) in [(0.0, style.dark ? 0x12191C : 0xF8F8F9), (0.64, style.dark ? 0x070C0E : 0xFAFAFA), (1.0, style.dark ? 0x2B2119 : 0xFFF0D4)] {
            let stop = GradientStop()
            stop.offset = offset
            stop.color = style.brush(UInt32(color)).color
            wash.gradientStops.append(stop)
        }
        card.background = wash
        return card
    }

    private func clusterArt() -> WinUI.Image? {
        #if SWIFT_PACKAGE
        let bundle = Bundle.module
        #else
        let bundle = Bundle.main
        #endif
        guard let file = bundle.url(forResource: "FleetClusterArt", withExtension: "png"), file.isFileURL else { return nil }
        let bitmap = BitmapImage()
        bitmap.uriSource = Uri(file.absoluteString)
        let picture = WinUI.Image()
        picture.width = 160
        picture.height = 96
        picture.stretch = .uniform
        picture.source = bitmap
        AutomationProperties.setAccessibilityView(picture, .raw)
        return picture
    }

    func minersToolbar() -> Grid {
        let style = sidebarStyle
        let tools = StackPanel()
        tools.orientation = .horizontal
        tools.spacing = 4
        let sort = control("Sort: " + order.rawValue, "dashboard.sort") { owner in
            owner.changeOrder()
            owner.dashboard()
        }
        let title = style.label("Sort", size: 13, bold: true)
        style.flat(sort, content: style.row(title, leading: style.glyph("\u{E8CB}")), height: 32)
        ToolTipService.setToolTip(sort, "Sort: " + order.rawValue)
        tools.children.append(sort)
        let settings = control("Change columns", "dashboard.columns") { $0.preferences() }
        style.tool(settings, "\u{E80A}", title: "Change columns")
        tools.children.append(settings)
        let heading = style.section(saved == nil ? "Sample miners" : "Saved miners", size: 17)
        return style.row(heading, trailing: tools)
    }
}
