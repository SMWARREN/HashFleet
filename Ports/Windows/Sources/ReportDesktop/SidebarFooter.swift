import ReportCore
import WinUI

extension MinerDashboard {
    var sidebarRate: String {
        if let snapshot { return SidebarReading(simulator: snapshot).rate }
        return estimate.hashrate.map { FleetFormat.hashrateWithUnit($0) } ?? "–"
    }

    func sidebarFooter() -> Border {
        let style = sidebarStyle
        let status: String
        let refreshTitle: String
        let dot: UInt32
        if snapshot != nil {
            status = "Simulator only"
            refreshTitle = "Refresh Virtual Gamma"
            dot = SidebarTile.overview.rgb
        } else if let saved {
            let current = saved.roster.entries.filter { saved.readings[$0.id]?.canReview == true }.count
            status = "\(current)/\(saved.roster.entries.count) fresh at capture"
            refreshTitle = saved.selection.map { destination == .dashboard ? "Refresh all saved miners" : "Refresh " + $0.name } ?? "Add miner"
            dot = current > 0 ? 0x398152 : 0x888B90
        } else {
            status = "Demo fleet"
            refreshTitle = "Refresh demo readings"
            dot = 0x398152
        }
        let refresh = control(refreshTitle, "fleet.refresh") { $0.refreshFromSidebar() }
        style.tool(refresh, saved != nil && saved?.selection == nil ? "\u{E710}" : "\u{E72C}", title: refreshTitle)
        let line = StackPanel()
        line.orientation = .horizontal
        line.spacing = 6
        line.children.append(style.dot(dot))
        line.children.append(style.label(status, size: 11.5, bold: true, secondary: true))
        let details = StackPanel()
        details.spacing = 1
        details.children.append(line)
        let rate = style.metric(sidebarRate)
        rate.textAlignment = .left
        rate.fontSize = 14
        rate.margin.left = 2
        details.children.append(rate)
        let bar = Border()
        bar.background = style.brush(style.dark ? 0x10181C : 0xFAFAFA)
        bar.borderThickness = .init(left: 0, top: 1, right: 0, bottom: 0)
        bar.borderBrush = style.brush(style.ink, alpha: 30)
        bar.padding = .init(left: 12, top: 7, right: 12, bottom: 7)
        bar.child = style.row(details, trailing: refresh)
        AutomationProperties.setAutomationId(bar, "fleet.footer")
        return bar
    }

    private func refreshFromSidebar() {
        if snapshot != nil { return load() }
        if let saved {
            guard let entry = saved.selection else { return editLocal(nil) }
            if destination == .dashboard { return refreshFleet() }
            return readLocal(address: entry.baseURL.absoluteString, name: entry.name, entry: entry)
        }
        let selection = selected?.id
        fleet = PreviewFleet()
        selected = fleet.miners.first { $0.id == selection } ?? fleet.miners.first
        backToDashboard()
    }
}
