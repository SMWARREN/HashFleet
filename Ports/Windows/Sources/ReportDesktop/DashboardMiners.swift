import Foundation
import ReportCore
import SwiftUI
import WinUI

/// The card is for navigation, not an editable settings payload. The stable
/// identity opens the corresponding miner even when the display is sorted.
struct DashboardMiner {
    let identity: UUID
    let name: String
    let reading: FleetReportSnapshot.Miner
    let sample: Bool
    var rate: Double? { reading.isCurrent ? reading.hashrateGHs : nil }
    var status: String {
        if sample { return "Sample" }
        return reading.observedAt == nil ? "Not read" : reading.freshness.rawValue
    }
}

extension MinerDashboard {
    func dashboardRows() -> [DashboardMiner] {
        if let saved {
            let report = localReport(saved)
            let rows = Dictionary(uniqueKeysWithValues: zip(saved.roster.entries.map(\.id), report.miners))
            return saved.visible(search: "", order: order).compactMap { entry in
                guard let row = rows[entry.id] else { return nil }
                return DashboardMiner(identity: entry.id, name: entry.name, reading: row, sample: false)
            }
        }
        return fleet.visible(search: "", order: order).map { item in
            let row = reportRow(id: item.id, info: item.info, observed: fleet.capturedAt, captured: fleet.capturedAt)
            return DashboardMiner(identity: item.deviceID, name: item.name, reading: row, sample: true)
        }
    }

    private func openCard(_ miner: DashboardMiner, history: Bool = false) {
        if let saved {
            guard !miner.sample, saved.roster.entries.contains(where: { $0.id == miner.identity }) else { return }
            saved.selectedID = miner.identity
        } else {
            guard miner.sample, let item = fleet.miners.first(where: { $0.deviceID == miner.identity }) else { return }
            selected = item
        }
        if history { self.history(aggregate: false) } else { overview() }
    }

    func minerPanel(_ miner: DashboardMiner) -> FrameworkElement {
        let style = sidebarStyle
        let row = miner.reading
        let box = StackPanel()
        box.spacing = 5
        let title = StackPanel()
        title.spacing = 2
        title.children.append(style.copyText(miner.name, size: 16, bold: true))
        let tint: UInt32 = miner.sample ? SidebarTile.overview.rgb : row.isCurrent ? 0x398152 : 0x888B90
        title.children.append(style.row(style.copyText(miner.status, bold: true, secondary: true), leading: style.dot(tint)))
        let rate = FleetReportSnapshot.formattedHashrate(miner.rate)
        let hashrate = metric("Hashrate", rate, size: miner.rate == nil ? 14 : 20)
        let header: FrameworkElement
        if DynamicTypeSize().isAccessibilitySize {
            title.children.append(hashrate)
            header = title
        } else {
            header = style.row(title, trailing: style.row(hashrate, trailing: style.glyph("\u{E76C}", size: 12, tint: style.muted)))
        }
        let open = control("Open \(miner.name), \(miner.status), \(rate)", "dashboard.card.\(row.id)") { $0.openCard(miner) }
        style.flat(open, content: header)
        open.padding = .init(left: 2, top: 2, right: 2, bottom: 2)
        box.children.append(open)
        let temp = FleetFormat.measurement(row.isCurrent ? row.temperatureCelsius : nil, unit: "°C")
        let power = FleetFormat.measurement(row.isCurrent ? row.powerWatts : nil, unit: "W", decimals: 1)
        box.children.append(pair(metric("Temperature", temp), metric("Power", power)))
        let extra = StackPanel()
        extra.spacing = 4
        extra.visibility = .collapsed
        if row.isCurrent {
            let fan = FleetFormat.measurement(row.fanRPM, unit: "RPM")
            let uptime = FleetFormat.measurement(row.uptimeSeconds.map { $0 / 3_600 }, unit: "h", decimals: 1)
            extra.children.append(pair(metric("Fan", fan), metric("Uptime", uptime)))
        } else {
            extra.children.append(style.copyText("Open this miner and refresh to check its readings."))
        }
        if let date = row.observedAt {
            let stamp = DateFormatter.localizedString(from: date, dateStyle: .short, timeStyle: .medium)
            extra.children.append(style.copyText("Observed \(stamp)", size: 12, secondary: true))
        }
        box.children.append(extra)
        box.children.append(style.separator())
        let more = disclosure(extra, miner: miner)
        let action = miner.sample ? "History" : "Controls"
        let destination = control("\(action) for \(miner.name)", "dashboard.action.\(row.id)") {
            $0.openCard(miner, history: miner.sample)
        }
        let icon = style.glyph(miner.sample ? "\u{E9D2}" : "\u{E9E9}", size: 13)
        style.flat(destination, content: style.row(style.copyText(action, bold: true), leading: icon), height: 32)
        box.children.append(pair(more, destination, fitTrailing: true))
        let border = style.card(box, inset: 12)
        border.verticalAlignment = .top
        return border
    }

    private func metric(_ name: String, _ value: String, size: Double = 16) -> StackPanel {
        let fields = StackPanel()
        fields.children.append(sidebarStyle.copyText(name, size: 12, secondary: true))
        fields.children.append(sidebarStyle.copyText(value, size: size, bold: true))
        return fields
    }

    private func pair(_ left: FrameworkElement, _ right: FrameworkElement, fitTrailing: Bool = false) -> FrameworkElement {
        if DynamicTypeSize().isAccessibilitySize {
            let stack = StackPanel()
            stack.spacing = 4
            stack.children.append(left)
            stack.children.append(right)
            return stack
        }
        if fitTrailing { return sidebarStyle.row(left, trailing: right) }
        let grid = Grid()
        grid.columnSpacing = 10
        grid.columnDefinitions.append(ColumnDefinition())
        grid.columnDefinitions.append(ColumnDefinition())
        grid.children.append(left)
        Grid.setColumn(right, 1)
        grid.children.append(right)
        return grid
    }

    private func disclosure(_ extra: StackPanel, miner: DashboardMiner) -> WinUI.Button {
        let style = sidebarStyle
        let label = style.copyText("More readings", bold: true)
        let arrow = style.glyph("\u{E70D}", size: 12)
        let button = control("More readings for \(miner.name)", "dashboard.more.\(miner.reading.id)") { [weak extra] _ in
            guard let extra else { return }
            extra.visibility = extra.visibility == .collapsed ? .visible : .collapsed
        }
        style.flat(button, content: style.row(label, leading: arrow), height: 32)
        button.padding = .init(left: 2, top: 4, right: 2, bottom: 4)
        _ = button.click.addHandler { [weak button, weak extra, weak label, weak arrow] _, _ in
            guard let button, let label else { return }
            let expanded = extra?.visibility == .visible
            label.text = expanded ? "Fewer readings" : "More readings"
            arrow?.text = expanded ? "\u{E70E}" : "\u{E70D}"
            AutomationProperties.setName(button, label.text + " for " + miner.name)
        }
        navigationControls.append(contentsOf: [extra, label, arrow, button])
        return button
    }
}
