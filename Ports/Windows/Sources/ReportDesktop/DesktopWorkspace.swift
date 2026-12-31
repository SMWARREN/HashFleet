import ReportCore
import SwiftUI
import UWP
import WinUI

enum DesktopRoute: String {
    case dashboard = "fleet.overview"
    case miner = "fleet.miner"
    case history = "fleet.history"
    case energy = "fleet.energy"
    case odds = "fleet.odds"
    case reports = "fleet.reports"
    case preferences = "fleet.settings"
}

/// The window retains the XAML objects, not their Swift projections. Keep the
/// layout owner alive for this page so SizeChanged survives the initial render.
final class DesktopWorkspace {
    let grid = Grid()
    private let rail = ColumnDefinition()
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
        let links = owner.makeNavigator()
        links.children.insertAt(0, close)
        sidebar.content = links
        sidebar.horizontalContentAlignment = .stretch
        sidebar.background = SolidColorBrush(UWP.Color(a: 255, r: 239, g: 243, b: 248))
        AutomationProperties.setAutomationId(sidebar, "workspace.sidebar")
        AutomationProperties.setName(sidebar, "Fleet navigation")
        grid.columnDefinitions.append(rail)
        grid.columnDefinitions.append(ColumnDefinition())
        Grid.setColumn(detail, 1)
        grid.children.append(sidebar)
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
        sidebar.visibility = visible ? .visible : .collapsed
        close.visibility = compact ? .visible : .collapsed
        detail.visibility = menuOpen ? .collapsed : .visible
        let label = compact ? "Fleet menu" : visible ? "Hide sidebar" : "Show sidebar"
        toggle.content = Text(label).fleetFont(.subheadline, weight: .semibold).native
        AutomationProperties.setName(toggle, label)
    }
}
