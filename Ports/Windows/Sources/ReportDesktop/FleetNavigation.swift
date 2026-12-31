import Foundation
import HashFleetCore
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    // Navigation shell only. The selected miner and report list are rendered by
    // FleetReportMinerPreview from the unchanged Mac app, not a second card UI.
    func makeNavigator() -> StackPanel {
        let sidebar = StackPanel()
        sidebar.margin = .init(left: 14, top: 16, right: 14, bottom: 20)
        sidebar.spacing = 6
        sidebar.children.append(Text("Hash Fleet").fleetFont(.headline, weight: .semibold).accessibilityAddTraits(.isHeader).native)
        if snapshot != nil {
            sidebar.children.append(sectionLabel("Simulator only"))
            sidebar.children.append(control("Virtual Gamma", "lab.overview", primary: true) { $0.overview() })
            sidebar.children.append(control("Miner diagnostics", "lab.diagnostics") { $0.diagnostics() })
            sidebar.children.append(control("History & mining activity", "lab.history") { $0.history(aggregate: false) })
            return sidebar
        }
        sidebar.children.append(Text(saved == nil ? "Demo fleet" : "My miners · " + (saved?.scopeLabel ?? ""))
            .fleetFont(.caption).foregroundStyle(.secondary).native)
        sidebar.children.append(navigationLink("Overview", .dashboard) { $0.dashboard() })
        let count = saved?.roster.entries.count ?? fleet.miners.count
        sidebar.children.append(sectionLabel("Miners (\(count))"))
        if saved != nil {
            sidebar.children.append(control("Add miner", "roster.add") { $0.editLocal(nil) })
        } else {
            sidebar.children.append(control("My miners", "roster.open") { $0.openRoster() })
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
        navigationControls.append(contentsOf: [sort, rows, filter])
        sidebar.children.append(sort)
        refreshList(rows)
        sidebar.children.append(rows)
        if count > 0 {
            sidebar.children.append(sectionLabel("Analytics & Insights"))
            sidebar.children.append(navigationLink("Fleet history", .history) { $0.history(aggregate: true) })
            sidebar.children.append(navigationLink("Energy & efficiency", .energy) { $0.energy() })
            sidebar.children.append(navigationLink("Solo odds", .odds) { $0.odds() })
            sidebar.children.append(navigationLink("Reports & export", .reports) { $0.reports() })
        }
        sidebar.children.append(sectionLabel("Management"))
        sidebar.children.append(navigationLink("App settings", .preferences) { $0.preferences() })
        if saved == nil {
            sidebar.children.append(control("Connect Virtual Gamma", "fleet.simulator") { $0.load() })
        } else {
            sidebar.children.append(control("Back to demo", "roster.demo") { owner in
                owner.saved = nil
                owner.search = ""
                owner.order = .original
                owner.dashboard()
            })
        }
        return sidebar
    }

    private func sectionLabel(_ title: String) -> FrameworkElement {
        Text(title).fleetFont(.caption, weight: .semibold).foregroundStyle(.secondary)
            .padding(.top, 12).accessibilityAddTraits(.isHeader).native
    }

    private func navigationLink(_ name: String, _ route: DesktopRoute, _ work: @escaping (MinerDashboard) -> Void) -> WinUI.Button {
        let button = control(name, route.rawValue, primary: destination == route, work)
        if destination == route { AutomationProperties.setName(button, name + ", selected") }
        return button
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
            let active = destination == .miner && miner.id == selected?.id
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
        start("Reports & export", outcome ?? scope + " · Names, addresses and credentials excluded", route: .reports)
        action("Back to dashboard", "back") { $0.backToDashboard() }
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
        cards(report.miners.map { FleetReportMinerPreview(miner: $0).native })
    }

}
