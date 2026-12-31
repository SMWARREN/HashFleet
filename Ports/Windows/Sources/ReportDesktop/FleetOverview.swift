import Foundation
import HashFleetCore
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    func dashboard() {
        guard snapshot == nil, selected != nil || saved != nil else { return overview() }
        returnToFleet = true
        start(saved == nil ? "Demo fleet" : "My miners", saved == nil ? "Simulated readings" : "Last verified readings · Manual refresh", route: .dashboard)
        let now = Date()
        let rows = dashboardRows()
        guard !rows.isEmpty else {
            page.children.append(sidebarStyle.copyText("No saved miners. Add a miner by address to begin."))
            action("Add miner", "dashboard.add", primary: true) { $0.editLocal(nil) }
            return
        }
        page.children.append(hero(rows))
        let trend: DashboardTrend?
        if let saved {
            let members = saved.roster.entries.map { ($0.id, saved.histories[$0.id] ?? SimulatorHistory()) }
            trend = SimulatorHistory.trend(members, window: dashboardWindow, now: now)
        } else {
            trend = fleet.trend(window: dashboardWindow)
        }
        page.children.append(trendCard(trend))
        page.children.append(minersToolbar())
        cards(rows.map(minerPanel))
        let shares = DashboardShare.slices(rows.map { ($0.identity, $0.name, $0.rate) })
        if shares.count > 1 { page.children.append(distribution(shares)) }
    }

    func changeOrder() {
        let choices = PreviewFleet.Sort.allCases
        order = choices[((choices.firstIndex(of: order) ?? 0) + 1) % choices.count]
    }

    func exitSavedFleet() {
        saved = nil
        search = ""
        order = .original
        dashboard()
    }

    func backToDashboard() {
        if returnToFleet { dashboard() } else { overview() }
    }

    func detailPanel(_ content: () -> Void) -> StackPanel {
        let root = page
        defer { page = root }
        page = StackPanel()
        page.spacing = 12
        content()
        return page
    }

    func cards(_ children: [FrameworkElement], detail: Bool = false) {
        guard !children.isEmpty else { return }
        let panel = Grid()
        panel.columnSpacing = 14
        panel.rowSpacing = 14
        for item in children { panel.children.append(item) }
        let limit = preferredColumns
        func arrange(_ panel: Grid) {
            let count = DesktopLayout.columns(width: panel.actualWidth, detail: detail,
                                              preferred: limit, largeText: DynamicTypeSize().isAccessibilitySize)
            let columns = min(count, children.count)
            guard panel.columnDefinitions.size != columns else { return }
            panel.columnDefinitions.clear()
            panel.rowDefinitions.clear()
            for _ in 0..<columns { panel.columnDefinitions.append(ColumnDefinition()) }
            for (index, child) in children.enumerated() {
                if index.isMultiple(of: columns) {
                    let row = RowDefinition()
                    row.height = .init(value: 1, gridUnitType: .auto)
                    panel.rowDefinitions.append(row)
                }
                Grid.setColumn(child, Int32(index % columns))
                Grid.setRow(child, Int32(index / columns))
            }
        }
        arrange(panel)
        _ = panel.sizeChanged.addHandler { [weak panel] _, _ in
            if let panel { arrange(panel) }
        }
        navigationControls.append(panel)
        page.children.append(panel)
    }

    func preferences() {
        start("App settings", "Windows · This session", route: .preferences)
        add(Text("Dashboard, detail and report columns").fleetFont(.headline, weight: .semibold))
        add(Text("Choose a maximum. Cards stack when the window is narrow or text is enlarged."))
        for (limit, label) in ["Automatic", "One column", "Two columns", "Three columns"].enumerated() {
            let current = preferredColumns == limit
            action(current ? label + " · Selected" : label, "columns.\(limit)", primary: current) { owner in
                owner.preferredColumns = limit
                owner.preferences()
            }
        }
        action("Overview", "settings.overview") { $0.dashboard() }
    }
}
