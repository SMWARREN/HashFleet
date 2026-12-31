import Foundation
import HashFleetCore
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    func dashboard() {
        guard snapshot == nil, selected != nil || saved != nil else { return overview() }
        returnToFleet = true
        start(saved == nil ? "Demo fleet" : "My miners", saved == nil ? "Simulated readings" : "Saved fleet · Verified readings", route: .dashboard)
        let now = Date()
        let rows = dashboardRows()
        guard !rows.isEmpty else {
            page.children.append(sidebarStyle.copyText("No saved miners. Add a miner by address to begin."))
            action("Add miner", "dashboard.add", primary: true) { $0.editLocal(nil) }
            return
        }
        page.children.append(hero(rows))
        if let saved { monitoringRow(saved) }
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
        if !essentials, shares.count > 1 { page.children.append(distribution(shares)) }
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
        start("App settings", displayNotice ?? "Windows · Display preferences", route: .preferences)
        displayNotice = nil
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
        add(Text("Dashboard view").fleetFont(.headline, weight: .semibold))
        action(essentials ? "Essentials · Show full dashboard" : "Full View · Switch to essentials", "settings.essentials") { owner in
            owner.essentials.toggle()
            owner.preferences()
        }
        add(Text("Appearance").fleetFont(.headline, weight: .semibold))
        for (index, title) in ["System", "Light", "Dark"].enumerated() {
            let current = appearance == index
            action(current ? title + " · Selected" : title, "appearance.\(index)", primary: current) { owner in
                owner.appearance = index
                owner.preferences()
            }
        }
        add(Text("Save the appearance, dashboard view and column limit. Refresh, alerts and calculator inputs stay in this session.")
            .fleetFont(.caption))
        action("Save display preferences", "settings.saveDisplay") { $0.saveDisplay() }
        action("Reset display preferences", "settings.resetDisplay") { owner in
            owner.preferredColumns = 0
            owner.essentials = false
            owner.appearance = 0
            owner.saveDisplay()
        }
        if let saved {
            add(Text("Refresh all saved miners on Overview").fleetFont(.headline, weight: .semibold))
            add(Text("Checks only the saved addresses using HTTP. Leaving Overview pauses checks. Returning to demo turns them off."))
            for seconds in [0, 15, 30, 60] {
                let label = seconds == 0 ? "Manual only" : "Every \(seconds) seconds"
                let current = saved.refreshSeconds == seconds
                action(current ? label + " · Selected" : label, "refresh.\(seconds)", primary: current) { owner in
                    saved.refreshSeconds = seconds
                    owner.preferences()
                }
            }
            action("Activity & alerts", "settings.alerts") { $0.activityPage() }
        } else {
            action("Guided demo", "settings.guide") { $0.guide() }
        }
    }
}
