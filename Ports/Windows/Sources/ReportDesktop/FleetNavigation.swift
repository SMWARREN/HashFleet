import Foundation
import HashFleetCore
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    // Navigation shell only. The selected miner and report list are rendered by
    // FleetReportMinerPreview from the unchanged Mac app, not a second card UI.
    func installNavigator() {
        let sidebar = StackPanel()
        sidebar.spacing = 8
        if let saved {
            sidebar.children.append(Text("My miners · \(saved.roster.entries.count) saved").fleetFont(.subheadline, weight: .semibold)
                .accessibilityAddTraits(.isHeader).native)
            sidebar.children.append(control("Add miner", "roster.add", primary: true) { $0.editLocal(nil) })
            sidebar.children.append(control("Back to demo", "roster.demo") { owner in
                owner.saved = nil
                owner.search = ""
                owner.order = .original
                owner.overview()
            })
        } else {
            sidebar.children.append(Text("Demo fleet · \(fleet.miners.count) miners").fleetFont(.subheadline, weight: .semibold)
                .accessibilityAddTraits(.isHeader).native)
            sidebar.children.append(control("My miners", "roster.open") { $0.openRoster() })
            let rate = FleetReportSnapshot.formattedHashrate(fleet.hashrate)
            let power = FleetFormat.measurement(fleet.watts, unit: "W", decimals: 1)
            sidebar.children.append(Text("\(rate) · \(power)").fleetFont(.headline).monospacedDigit().native)
        }
        let filter = TextBox()
        filter.placeholderText = "Find a miner"
        filter.text = search
        AutomationProperties.setName(filter, "Find a miner")
        AutomationProperties.setAutomationId(filter, "fleet.search")
        sidebar.children.append(filter)
        let rows = StackPanel()
        rows.spacing = 6
        let sort = control("Sort: " + order.rawValue, "fleet.sort") { [weak rows] owner in
            let choices = PreviewFleet.Sort.allCases
            let index = choices.firstIndex(of: owner.order) ?? 0
            owner.order = choices[(index + 1) % choices.count]
            if let rows { owner.refreshList(rows) }
        }
        // Preserve the edit cursor and keyboard focus. Only rebuild the results.
        _ = sort.click.addHandler { [weak self, weak sort] _, _ in
            guard let self, let sort else { return }
            let title = "Sort: " + self.order.rawValue
            sort.content = Text(title).fleetFont(.subheadline, weight: .semibold).native
            AutomationProperties.setName(sort, title)
        }
        _ = filter.textChanged.addHandler { [weak self, weak rows, weak filter] _, _ in
            guard let self, let rows, let filter else { return }
            self.search = filter.text
            self.refreshList(rows)
        }
        navigationControls = [sort, rows, filter]
        sidebar.children.append(sort)
        refreshList(rows)
        sidebar.children.append(rows)
        sidebar.children.append(Divider().native)
        if saved == nil {
            sidebar.children.append(control("Fleet history", "fleet.history") { $0.history(aggregate: true) })
            sidebar.children.append(control("Energy & efficiency", "fleet.energy") { $0.energy() })
            sidebar.children.append(control("Solo odds", "fleet.odds") { $0.odds() })
        }
        if saved?.roster.entries.isEmpty != true {
            sidebar.children.append(control("Reports & export", "fleet.reports") { $0.reports() })
        }
        let detail = StackPanel()
        detail.spacing = 12
        page.children.append(readingLayout(sidebar, detail, sidebar: true))
        page = detail
    }

    private func refreshList(_ rows: StackPanel) {
        rows.children.clear()
        if let saved { return refreshLocalList(saved, rows: rows) }
        let visible = fleet.visible(search: search, order: order)
        if visible.isEmpty {
            rows.children.append(Text("No matching miners").fleetFont(.caption).native)
        }
        for miner in visible {
            let rate = FleetReportSnapshot.formattedHashrate(miner.rate)
            let title = "\(miner.name)\n\(rate)"
            let active = miner.id == selected?.id
            let button = control(title, "fleet.miner.\(miner.id)", primary: active) { owner in
                owner.selected = miner
                owner.overview()
            }
            if active { AutomationProperties.setName(button, title + ", selected") }
            rows.children.append(button)
        }
    }

    func showShares(_ miner: PreviewFleet.Miner) {
        add(Text("Shares").fleetFont(.headline).accessibilityAddTraits(.isHeader))
        for (label, value) in miner.shares {
            add(Text("\(label): \(value)").fleetFont(.subheadline).monospacedDigit())
        }
        add(Text("Best share: \(miner.info.bestDiff)   ·   Session: \(miner.info.bestSessionDiff)")
            .fleetFont(.subheadline, weight: .semibold).padding(12)
            .background(.surface, in: RoundedRectangle(cornerRadius: 12)))
    }

    func reportRow(id: Int, info: MinerInfo, observed: Date?, captured: Date) -> FleetReportSnapshot.Miner {
        func value(_ key: String) -> Double? { FleetReportSnapshot.usable(info[key]?.doubleValue) }
        return FleetReportSnapshot.Miner(
            id: id, connection: observed == nil ? .unknown : .online,
            freshness: .classify(observedAt: observed, capturedAt: captured, isCached: false),
            observedAt: observed, hashrateGHs: value("hashRate"), powerWatts: value("power"),
            temperatureCelsius: value("temp"), fanRPM: value("fanrpm"), uptimeSeconds: value("uptimeSeconds")
        )
    }

    private func reports(_ outcome: String? = nil) {
        let scope = saved == nil ? "All demo miners" : "My miners · Last reads in this session"
        start("Reports & export", outcome ?? scope + " · Names, addresses and credentials excluded")
        action("Back to dashboard", "back") { $0.overview() }
        let report = saved.map(localReport) ?? FleetReportSnapshot(capturedAt: fleet.capturedAt, isDemo: true, miners: fleet.miners.map {
            reportRow(id: $0.id, info: $0.info, observed: fleet.capturedAt, captured: fleet.capturedAt)
        })
        add(Text(FleetReportSnapshot.privacyNote).fleetFont(.caption).foregroundStyle(.secondary))
        action("Save anonymous CSV to Documents", "report.save", primary: true) { owner in
            do {
                let folder = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                         appropriateFor: nil, create: true)
                let prefix = report.isDemo ? "HashFleet-demo-" : "HashFleet-report-"
                let file = folder.appendingPathComponent(prefix + UUID().uuidString + ".csv")
                try FleetReportCSV.encode(report).write(to: file, options: .withoutOverwriting)
                owner.reports("Saved: " + file.path)
            } catch {
                owner.reports("Could not save the report. Check access to Documents.")
            }
        }
        for row in report.miners { page.children.append(FleetReportMinerPreview(miner: row).native) }
    }

    private func energy() {
        start("Energy & efficiency", "Demo fleet · Current power held constant for 24 hours")
        action("Back to dashboard", "back") { $0.overview() }
        let readings = [("Power", fleet.watts, "W"), ("Efficiency", fleet.efficiency, "J/TH"),
                        ("Est. daily energy", fleet.kWhPerDay, "kWh/day")]
        for (title, value, unit) in readings {
            add(Text(title + ": " + FleetFormat.measurement(value, unit: unit, decimals: 2))
                .fleetFont(.headline).monospacedDigit().padding(14).background(.surface, in: RoundedRectangle(cornerRadius: 14)))
        }
        add(Text("Miner-reported DC estimates only. Not a wall meter, utility bill or electrical safety assessment.")
            .fleetFont(.caption).foregroundStyle(.secondary))
    }

    private func odds(days: Int = 30) {
        start("Solo odds", "Demo fleet · \(days) days · Illustrative difficulty of 100 trillion")
        action("Back to dashboard", "back") { $0.overview() }
        if let probability = fleet.probability(difficulty: 1e14, days: days) {
            add(Text(FleetFormat.number(probability * 100, decimals: 8) + "% chance of at least one block")
                .fleetFont(.headline).monospacedDigit().padding(14).background(.surface, in: RoundedRectangle(cornerRadius: 14)))
        } else {
            add(Text("Unavailable without reported hashrate."))
        }
        add(Text("Constant difficulty and hashrate. No live chain data, pool rewards or payout prediction.")
            .fleetFont(.caption).foregroundStyle(.secondary))
        for span in [1, 30, 365] {
            action(span == 1 ? "1 day" : "\(span) days", "odds.\(span)", primary: span == days) { $0.odds(days: span) }
        }
    }
}
