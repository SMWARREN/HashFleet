import HashFleetCore
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    func insightRows(fresh: Bool = false) -> [(String, MinerInfo?)] {
        guard let saved else { return fleet.miners.map { ($0.name, $0.info) } }
        let rows = localReport(saved).miners
        return zip(saved.roster.entries, rows).map { entry, row in
            (entry.name, fresh && !row.isCurrent ? nil : saved.readings[entry.id]?.info)
        }
    }

    func insightCards(_ names: [String], _ insights: FleetInsights, fields: (FleetInsights.Reading) -> [(String, String)]) {
        if names.isEmpty { add(Text("No saved miners")) }
        let style = sidebarStyle
        let content: [FrameworkElement] = zip(names, insights.rows).map { name, row in
            let panel = StackPanel()
            panel.spacing = 8
            panel.children.append(style.section(name))
            for (title, value) in fields(row) {
                let caption = style.copyText(title, secondary: true)
                let number = style.copyText(value, bold: true)
                number.isTextSelectionEnabled = true
                panel.children.append(style.row(caption, trailing: number))
            }
            return style.card(panel)
        }
        cards(content)
    }

    func networkInsights() {
        start("Network insights", saved == nil ? "Demo fleet · Sample readings" : "My miners · Last verified readings", route: .network)
        action("Back to dashboard", "back") { $0.backToDashboard() }
        let rows = insightRows()
        let insights = FleetInsights(rows.map { $0.1 })
        add(Text("Fleet hashrate: " + FleetReportSnapshot.formattedHashrate(estimate.hashrate)).fleetFont(.headline, weight: .semibold))
        let unknown = rows.count - insights.primary - insights.fallback
        add(Text("Pool connections · \(insights.primary) primary · \(insights.fallback) fallback · \(unknown) unreported"))
        insightCards(rows.map { $0.0 }, insights) { row in
            let upstream = row.fallback.map { $0 ? "Fallback pool" : "Primary pool" } ?? "Not reported"
            return [("Wi-Fi", FleetFormat.measurement(row.signal, unit: "dBm")), ("Connection", upstream),
                    ("Response", FleetFormat.measurement(row.response, unit: "ms", decimals: 1)),
                    ("Pool difficulty", row.difficulty.map { FleetFormat.number($0) } ?? "Not reported")]
        }
        add(Text("Local readings only. Solo odds use the difficulty you enter, not a live network feed.").fleetFont(.caption))
        action("Calculate solo odds", "network.odds") { $0.odds() }
        action("View fleet history", "network.history") { $0.history(aggregate: true) }
    }

    func achievements() {
        start("Achievements", saved == nil ? "Demo fleet · Sample records" : "My miners · Last verified readings", route: .achievements)
        action("Back to dashboard", "back") { $0.backToDashboard() }
        let rows = insightRows()
        let insights = FleetInsights(rows.map { $0.1 })
        add(Text("Best shares").fleetFont(.headline, weight: .semibold))
        if let good = insights.accepted, let bad = insights.rejected {
            let acceptance = insights.acceptance.map { FleetFormat.number($0, decimals: 2) + "% accepted" } ?? "No shares yet"
            add(Text("\(acceptance) · \(FleetFormat.number(good)) accepted · \(FleetFormat.number(bad)) rejected"))
        }
        add(Text("Paired share counters: \(insights.paired) of \(rows.count) miners").fleetFont(.caption))
        insightCards(rows.map { $0.0 }, insights) { row in
            func count(_ value: Int?) -> String { value.map { FleetFormat.number(Double($0)) } ?? "Not reported" }
            return [("Best", row.best ?? "Not reported"), ("Session", row.session ?? "Not reported"),
                    ("Accepted", count(row.accepted)), ("Rejected", count(row.rejected)), ("Blocks reported", count(row.blocks))]
        }
        add(Text("Records come from each miner. Share difficulty is not a confirmed block.").fleetFont(.caption))
        if let saved {
            let events = saved.watch.events.filter { $0.kind == .best || $0.kind == .block }
            add(Text("This session · \(events.count) new records in recent activity"))
            action("View recent activity", "records.activity") { $0.activityPage() }
        }
    }

    func about() {
        start("About Hash Fleet", "Windows · Native desktop preview", route: .about)
        action("Back to dashboard", "back") { $0.backToDashboard() }
        add(Text("Hash Fleet").fleetFont(.headline, weight: .semibold))
        add(Text("Check miners, compare readings and review settings before sending changes. Demo readings never contact a miner."))
        add(Text("My miners stores names, addresses and hardware identifiers on this PC. Reports omit these details."))
        action("App settings", "about.settings") { $0.preferences() }
        action("Support Hash Fleet", "about.support") { $0.support() }
    }

    func support() {
        start("Support Hash Fleet", "Windows · Feedback and help", route: .support)
        action("Back to dashboard", "back") { $0.backToDashboard() }
        add(Text("Report a problem").fleetFont(.headline, weight: .semibold))
        add(Text("Include your Windows version and steps to reproduce the issue. Use the demo fleet for screenshots. " +
                 "Remove addresses, wallet and worker details, and credentials."))
        let link = TextBlock()
        link.text = "https://github.com/SMWARREN/HashFleet/issues"
        link.isTextSelectionEnabled = true
        link.textWrapping = .wrap
        link.foreground = sidebarStyle.brush(sidebarStyle.dark ? 0x94C8FF : 0x155F9F)
        page.children.append(link)
        add(Text("Copy the address into a browser to send feedback. Nothing is uploaded by this app.").fleetFont(.caption))
        action("About Hash Fleet", "support.about") { $0.about() }
    }
}
