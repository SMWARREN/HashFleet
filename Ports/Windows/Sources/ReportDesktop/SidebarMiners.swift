import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    // Keep a real TextBox even when showing only the magnifier. Keyboard focus
    // expands it in place, and editing never destroys its cursor or selection.
    func minerSearch(_ rows: StackPanel) -> Grid {
        let style = sidebarStyle
        let filter = TextBox()
        filter.minWidth = 0
        filter.fontSize = 13
        filter.placeholderText = "Find a miner"
        filter.text = search
        filter.cornerRadius = .init(topLeft: 9, topRight: 9, bottomRight: 9, bottomLeft: 9)
        let symbol = style.glyph("\u{E721}")
        symbol.isHitTestVisible = false
        let host = Grid()
        host.children.append(filter)
        host.children.append(symbol)
        AutomationProperties.setName(filter, "Find a miner")
        AutomationProperties.setAutomationId(filter, "fleet.search")
        ToolTipService.setToolTip(filter, "Find a miner")
        let resize = { [weak filter, weak host, weak symbol] (focus: Bool) in
            guard let filter, let host, let symbol else { return }
            let open = focus || !filter.text.isEmpty
            host.width = open ? 152 : 32
            symbol.visibility = open ? .collapsed : .visible
            filter.placeholderText = open ? "Find a miner" : ""
        }
        resize(false)
        _ = filter.gotFocus.addHandler { _, _ in resize(true) }
        _ = filter.lostFocus.addHandler { _, _ in resize(false) }
        _ = filter.textChanged.addHandler { [weak self, weak rows, weak filter] _, _ in
            guard let self, let rows, let filter else { return }
            self.search = filter.text
            resize(filter.focusState != .unfocused)
            self.refreshList(rows)
        }
        navigationControls.append(contentsOf: [rows, host, symbol, filter])
        return host
    }

    func minerHeading(_ count: Int, _ rows: StackPanel) -> Grid {
        let style = sidebarStyle
        let tools = StackPanel()
        tools.orientation = .horizontal
        tools.spacing = 4
        let add = control("Add miner", "roster.add") { owner in
            if owner.saved == nil { owner.openRoster(adding: true) } else { owner.editLocal(nil) }
        }
        style.tool(add, "\u{E710}", title: "Add miner to My miners", color: style.accent)
        tools.children.append(add)
        let title = "Sort: " + order.rawValue
        let sort = control(title, "fleet.sort") { [weak rows] owner in
            let choices = PreviewFleet.Sort.allCases
            let index = choices.firstIndex(of: owner.order) ?? 0
            owner.order = choices[(index + 1) % choices.count]
            if let rows { owner.refreshList(rows) }
        }
        style.tool(sort, "\u{E8CB}", title: title, color: style.accent)
        _ = sort.click.addHandler { [weak self, weak sort] _, _ in
            guard let self, let sort else { return }
            let title = "Sort: " + self.order.rawValue
            AutomationProperties.setName(sort, title)
            ToolTipService.setToolTip(sort, title)
        }
        navigationControls.append(sort)
        tools.children.append(sort)
        let text = style.label("Miners (\(count))", size: 16)
        AutomationProperties.setHeadingLevel(text, .level1)
        let titleRow = style.row(text, trailing: tools)
        titleRow.margin = .init(left: 2, top: 13, right: 4, bottom: 4)
        return titleRow
    }

    func refreshList(_ rows: StackPanel) {
        rows.children.clear()
        if let saved {
            for entry in saved.visible(search: search, order: order) {
                let active = destination == .miner && saved.selectedID == entry.id
                let reading = SidebarReading(saved: saved.readings[entry.id])
                rows.children.append(minerLink((entry.name, entry.baseURL.absoluteString), "roster.miner." + entry.id.uuidString,
                                               reading, active: active) { owner in
                    owner.saved?.selectedID = entry.id
                    owner.overview()
                })
            }
        } else {
            for miner in fleet.visible(search: search, order: order) {
                let active = destination == .miner && miner.id == selected?.id
                rows.children.append(minerLink((miner.name, miner.sampleHost), "fleet.miner.\(miner.id)",
                                               SidebarReading(demo: miner), active: active) { owner in
                    owner.selected = miner
                    owner.overview()
                })
            }
        }
        if rows.children.size == 0 {
            let empty = saved?.roster.entries.isEmpty == true ? "No saved miners" : "No matching miners"
            rows.children.append(sidebarStyle.label(empty, size: 12, secondary: true))
        }
    }

    func minerLink(_ identity: (String, String), _ id: String, _ reading: SidebarReading,
                   active: Bool, _ work: @escaping (MinerDashboard) -> Void) -> WinUI.Button {
        let style = sidebarStyle
        let (name, address) = identity
        let title = [name, address, reading.status, reading.rate, reading.temperature].joined(separator: ", ")
        let button = control(title + (active ? ", selected" : ""), id, work)
        let labels = StackPanel()
        labels.spacing = 1
        labels.children.append(style.label(name, size: 14, bold: true))
        labels.children.append(style.label(address, size: 11.5, secondary: true))
        let values = StackPanel()
        values.spacing = 2
        values.verticalAlignment = .center
        values.children.append(style.metric(reading.rate))
        values.children.append(style.metric(reading.temperature, secondary: true))
        let row: FrameworkElement
        if DynamicTypeSize().isAccessibilitySize {
            labels.children.append(style.label(reading.rate + "   " + reading.temperature, size: 12))
            row = style.row(labels, leading: style.dot(reading.dot))
        } else {
            row = style.row(labels, leading: style.dot(reading.dot), trailing: values)
        }
        style.flat(button, content: row, active: active, height: 51)
        ToolTipService.setToolTip(button, title)
        return button
    }
}
