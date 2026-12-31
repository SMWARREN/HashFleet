import Foundation
import HashFleetCore
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    func dashboard() {
        guard snapshot == nil, selected != nil || saved != nil else { return overview() }
        returnToFleet = true
        start("Overview", saved == nil ? "Demo fleet · Sample readings" : "My miners · Last verified readings", route: .dashboard)
        let rate = FleetReportSnapshot.formattedHashrate(estimate.hashrate)
        let power = FleetFormat.measurement(estimate.watts, unit: "W", decimals: 1)
        add(Text("\(rate)   ·   \(power)").fleetFont(.headline, weight: .semibold).monospacedDigit())
        let panels: [FrameworkElement]
        if let saved {
            let report = localReport(saved)
            panels = zip(saved.roster.entries, report.miners).map { entry, miner in
                minerPanel(entry.name, miner) { owner in
                    owner.saved?.selectedID = entry.id
                    owner.overview()
                }
            }
        } else {
            panels = fleet.miners.map { item in
                let row = reportRow(id: item.id, info: item.info, observed: fleet.capturedAt, captured: fleet.capturedAt)
                return minerPanel(item.name, row) { owner in
                    owner.selected = item
                    owner.overview()
                }
            }
        }
        if panels.isEmpty {
            add(Text("No saved miners. Add one by address from the fleet menu."))
        } else {
            cards(panels)
        }
    }

    private func minerPanel(_ name: String, _ row: FleetReportSnapshot.Miner,
                            open: @escaping (MinerDashboard) -> Void) -> FrameworkElement {
        let box = StackPanel()
        box.spacing = 6
        let button = control(name + "  ›", "dashboard.card.\(row.id)", open)
        AutomationProperties.setName(button, "Open " + name)
        box.children.append(button)
        box.children.append(FleetReportMinerPreview(miner: row).native)
        return box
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
