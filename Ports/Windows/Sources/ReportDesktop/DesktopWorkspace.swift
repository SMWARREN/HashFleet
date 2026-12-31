import ReportCore
import SwiftUI
import UWP
import WinUI

enum DesktopRoute: String {
    case dashboard = "fleet.overview"
    case miner = "fleet.miner"
    case activity = "fleet.activity"
    case guide = "fleet.guide"
    case history = "fleet.history"
    case energy = "fleet.energy"
    case odds = "fleet.odds"
    case reports = "fleet.reports"
    case preferences = "fleet.settings"
    case network = "fleet.network"
    case achievements = "fleet.achievements"
    case backup = "fleet.backup"
    case about = "fleet.about"
    case support = "fleet.support"
}

/// The window retains the XAML objects, not their Swift projections. Keep the
/// layout owner alive for this page so SizeChanged survives the initial render.
final class DesktopWorkspace {
    let grid = Grid()
    private let rail = ColumnDefinition()
    private let navigation = Grid()
    private let sidebar = ScrollViewer()
    private let detail: ScrollViewer
    private let toggle: WinUI.Button
    private let close: WinUI.Button
    private weak var owner: MinerDashboard?
    private var menuOpen = false
    private var previousWidth: Double?

    init(owner: MinerDashboard, content: ScrollViewer, heading: FrameworkElement) {
        self.owner = owner
        detail = content
        toggle = owner.control("Show sidebar", "workspace.toggle") { $0.workspace?.toggleSidebar() }
        close = owner.control("Back to content", "workspace.close") { $0.workspace?.toggleSidebar() }
        let style = owner.sidebarStyle
        sidebar.content = owner.makeNavigator(close: close)
        sidebar.horizontalContentAlignment = .stretch
        navigation.background = style.brush(style.surface)
        let footerHeight = RowDefinition()
        footerHeight.height = .init(value: 1, gridUnitType: .auto)
        navigation.rowDefinitions.append(RowDefinition())
        navigation.rowDefinitions.append(footerHeight)
        navigation.children.append(sidebar)
        let footer = owner.sidebarFooter()
        Grid.setRow(footer, 1)
        navigation.children.append(footer)
        AutomationProperties.setAutomationId(sidebar, "workspace.sidebar")
        AutomationProperties.setName(sidebar, "Fleet navigation")
        grid.columnDefinitions.append(rail)
        grid.columnDefinitions.append(ColumnDefinition())
        Grid.setColumn(detail, 1)
        grid.children.append(navigation)
        grid.children.append(detail)
        let top = Grid()
        top.columnSpacing = 10
        let buttonWidth = ColumnDefinition()
        buttonWidth.width = .init(value: 1, gridUnitType: .auto)
        top.columnDefinitions.append(ColumnDefinition())
        top.columnDefinitions.append(buttonWidth)
        heading.verticalAlignment = .center
        top.children.append(heading)
        Grid.setColumn(toggle, 1)
        top.children.append(toggle)
        owner.page.children.append(top)
        _ = grid.sizeChanged.addHandler { [weak self] _, _ in self?.arrange() }
        arrange()
    }

    private func toggleSidebar() {
        guard let owner else { return }
        if DesktopLayout.sidebar(width: grid.actualWidth) == nil {
            menuOpen.toggle()
        } else {
            owner.hideSidebar.toggle()
        }
        previousWidth = nil
        arrange()
    }

    private func arrange() {
        let width = grid.actualWidth
        guard previousWidth != width, let owner else { return }
        previousWidth = width
        let fittingWidth = DesktopLayout.sidebar(width: width)
        let compact = fittingWidth == nil
        if !compact { menuOpen = false }
        let visible = compact ? menuOpen : !owner.hideSidebar
        rail.width = .init(value: visible ? (fittingWidth ?? width) : 0, gridUnitType: .pixel)
        navigation.visibility = visible ? .visible : .collapsed
        detail.visibility = menuOpen ? .collapsed : .visible
        toggle.visibility = visible ? .collapsed : .visible
        // Only the visible side owns the toggle ID. In compact mode the menu
        // takes over the window and has a distinct return-to-content action.
        AutomationProperties.setAutomationId(toggle, visible ? "" : "workspace.toggle")
        AutomationProperties.setAutomationId(close, compact ? "workspace.close" : visible ? "workspace.toggle" : "")
        owner.sidebarStyle.tool(close, compact ? "\u{E711}" : "\u{E90C}", title: compact ? "Back to content" : "Hide sidebar")
        let style = owner.sidebarStyle
        style.tool(toggle, compact ? "\u{E700}" : "\u{E90C}", title: compact ? "Fleet menu" : "Show sidebar")
    }
}
