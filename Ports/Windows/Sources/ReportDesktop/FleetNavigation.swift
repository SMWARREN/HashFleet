import Foundation
import HashFleetCore
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    var sidebarStyle: SidebarStyle { SidebarStyle(dark: FleetTheme.dark) }

    func makeNavigator(close: WinUI.Button) -> StackPanel {
        let sidebar = StackPanel()
        let style = sidebarStyle
        sidebar.margin = .init(left: 12, top: 6, right: 12, bottom: 16)
        sidebar.spacing = 3
        let rows = StackPanel()
        rows.spacing = 3
        let tools = StackPanel()
        tools.orientation = .horizontal
        tools.spacing = 4
        if snapshot == nil { tools.children.append(minerSearch(rows)) }
        tools.children.append(close)
        sidebar.children.append(style.row(style.heading("Fleet", gap: 4), trailing: tools))
        if let snapshot {
            sidebar.children.append(style.heading("Simulator only"))
            sidebar.children.append(minerLink(("Virtual Gamma", "127.0.0.1:18388"), "lab.overview",
                                             SidebarReading(simulator: snapshot), active: destination == .miner) { $0.overview() })
            sidebar.children.append(shortcut("Miner diagnostics", "lab.diagnostics", "\u{E9D9}") { $0.diagnostics() })
            sidebar.children.append(shortcut("History & mining activity", "lab.history", "\u{E9D2}") { $0.history(aggregate: false) })
            return sidebar
        }
        let count = saved?.roster.entries.count ?? fleet.miners.count
        sidebar.children.append(navigationLink("Overview", .dashboard, .overview) { $0.dashboard() })
        sidebar.children.append(minerHeading(count, rows))
        refreshList(rows)
        sidebar.children.append(rows)
        sidebar.children.append(style.heading("Analytics & Insights"))
        sidebar.children.append(navigationLink("Network insights", .network, .network) { $0.networkInsights() })
        sidebar.children.append(navigationLink("Energy & Efficiency", .energy, .energy) { $0.energy() })
        sidebar.children.append(navigationLink("Achievements", .achievements, .achievements) { $0.achievements() })
        sidebar.children.append(navigationLink("Reports & Export", .reports, .reports) { $0.reports() })
        sidebar.children.append(style.heading("Management"))
        sidebar.children.append(navigationLink("Backup & Restore", .backup, .backup) { $0.backup() })
        sidebar.children.append(navigationLink("App settings", .preferences, .settings) { $0.preferences() })
        sidebar.children.append(navigationLink("About Hash Fleet", .about, .about) { $0.about() })
        sidebar.children.append(navigationLink("Support Hash Fleet", .support, .support) { $0.support() })
        sidebar.children.append(style.heading("More tools"))
        sidebar.children.append(shortcut("Activity & alerts", "fleet.activity", "\u{EA8F}") { $0.activityPage() })
        if saved == nil { sidebar.children.append(shortcut("Guided demo", "fleet.guide", "\u{E897}") { $0.guide() }) }
        if count > 0 {
            sidebar.children.append(shortcut("Fleet history", "fleet.history", "\u{E9D2}") { $0.history(aggregate: true) })
            sidebar.children.append(shortcut("Solo odds", "fleet.odds", "\u{E8EF}") { $0.odds() })
        }
        if saved == nil {
            sidebar.children.append(shortcut("My miners", "roster.open", "\u{E772}") { $0.openRoster() })
            sidebar.children.append(shortcut("Connect Virtual Gamma", "fleet.simulator", "\u{E839}") { $0.load() })
        } else {
            sidebar.children.append(shortcut("Back to demo", "roster.demo", "\u{E72B}") { owner in
                owner.exitSavedFleet()
            })
        }
        return sidebar
    }

    private func shortcut(_ name: String, _ id: String, _ symbol: String, _ work: @escaping (MinerDashboard) -> Void) -> WinUI.Button {
        let style = sidebarStyle
        let button = control(name, id, work)
        let row = style.row(style.label(name), leading: style.glyph(symbol, tint: style.muted))
        style.flat(button, content: row, active: destination?.rawValue == id)
        return button
    }

    private func navigationLink(_ name: String, _ route: DesktopRoute, _ tile: SidebarTile,
                                _ work: @escaping (MinerDashboard) -> Void) -> WinUI.Button {
        let style = sidebarStyle
        let rate = route == .dashboard ? sidebarRate : nil
        let title = name + (rate.map { ", " + $0 } ?? "") + (destination == route ? ", selected" : "")
        let button = control(title, route.rawValue, work)
        let row = style.row(style.label(name), leading: style.tile(tile), trailing: rate.map { style.summary($0) })
        style.flat(button, content: row, active: destination == route)
        return button
    }

    func reportRow(id: Int, info: MinerInfo, observed: Date?, captured: Date) -> FleetReportSnapshot.Miner {
        func value(_ key: String) -> Double? { FleetReportSnapshot.usable(info[key]?.doubleValue) }
        return FleetReportSnapshot.Miner(
            id: id, connection: observed == nil ? .unknown : .online,
            freshness: .classify(observedAt: observed, capturedAt: captured, isCached: false),
            observedAt: observed, hashrateGHs: value("hashRate"), powerWatts: FleetReportSnapshot.isFreshPowerObservation(
                observedAt: observed, capturedAt: captured
            ) ? value("power") : nil,
            temperatureCelsius: value("temp"), fanRPM: value("fanrpm"), uptimeSeconds: value("uptimeSeconds")
        )
    }

    private static func reportPDF(_ report: FleetReportSnapshot) throws -> Data {
        let rows = report.miners.map { row in
            AnonymousPDF.Content.Miner(id: row.id, connection: row.connection.rawValue, freshness: row.freshness.rawValue,
                                      observedAt: row.observedAt, hashrateGHs: row.hashrateGHs, powerWatts: row.powerWatts,
                                      temperatureCelsius: row.temperatureCelsius, fanRPM: row.fanRPM, uptimeSeconds: row.uptimeSeconds,
                                      includedInSubtotals: row.isCurrent)
        }
        return try AnonymousPDF.encode(.init(capturedAt: report.capturedAt, isDemo: report.isDemo, miners: rows))
    }

    private func reports(_ outcome: String? = nil) {
        let scope = saved == nil ? "All demo miners" : "My miners · Last reads in this session"
        start("Reports & export", outcome ?? scope + " · Names, addresses and credentials excluded", route: .reports)
        action("Back to dashboard", "back") { $0.backToDashboard() }
        let report = saved.map(localReport) ?? FleetReportSnapshot(capturedAt: fleet.capturedAt, isDemo: true, miners: fleet.miners.map {
            reportRow(id: $0.id, info: $0.info, observed: fleet.capturedAt, captured: fleet.capturedAt)
        })
        add(Text(FleetReportSnapshot.privacyNote).fleetFont(.caption).foregroundStyle(.secondary))
        for format in ["csv", "pdf"] {
            let id = format == "csv" ? "report.save" : "report.pdf"
            action("Save anonymous \(format.uppercased()) to Documents", id, primary: format == "csv") { owner in
                do {
                    let folder = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask,
                                                             appropriateFor: nil, create: true)
                    let prefix = report.isDemo ? "HashFleet-demo-" : "HashFleet-report-"
                    let file = folder.appendingPathComponent(prefix + UUID().uuidString).appendingPathExtension(format)
                    let data = try format == "csv" ? FleetReportCSV.encode(report) : Self.reportPDF(report)
                    try data.write(to: file, options: .withoutOverwriting)
                    owner.reports("Saved: " + file.path)
                } catch {
                    owner.reports("Could not save the report. Check access to Documents.")
                }
            }
        }
        cards(report.miners.map { FleetReportMinerPreview(miner: $0).native })
    }

}
