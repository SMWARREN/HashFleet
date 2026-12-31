import HashFleetCore
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    private var sidebarReadings: [(String, MinerInfo?)] {
        if let saved {
            return saved.roster.entries.map { ($0.name, saved.readings[$0.id]?.info) }
        }
        return fleet.miners.map { ($0.name, $0.info) }
    }

    func networkInsights() {
        start("Network insights", saved == nil ? "Demo fleet · Sample readings" : "My miners · Last verified readings", route: .network)
        action("Back to dashboard", "back") { $0.backToDashboard() }
        add(Text("Fleet hashrate: " + FleetReportSnapshot.formattedHashrate(estimate.hashrate)).fleetFont(.headline, weight: .semibold))
        for (name, info) in sidebarReadings {
            let signal = FleetFormat.measurement(info?["wifiRSSI"]?.doubleValue, unit: "dBm")
            let upstream = info?["isUsingFallbackStratum"]?.boolValue.map { $0 ? "Fallback pool" : "Primary pool" } ?? "Pool not reported"
            add(Text(name + "\nWi-Fi: " + signal + "   ·   " + upstream).fleetFont(.subheadline)
                .padding(12).background(.surface, in: RoundedRectangle(cornerRadius: 12)))
        }
        add(Text("Local readings only. Solo odds use the difficulty you enter, not a live network feed.").fleetFont(.caption))
        action("Calculate solo odds", "network.odds") { $0.odds() }
        action("View fleet history", "network.history") { $0.history(aggregate: true) }
    }

    func achievements() {
        start("Achievements", saved == nil ? "Demo fleet · Sample records" : "My miners · Last verified readings", route: .achievements)
        action("Back to dashboard", "back") { $0.backToDashboard() }
        add(Text("Best shares").fleetFont(.headline, weight: .semibold))
        if sidebarReadings.isEmpty { add(Text("No saved miners")) }
        for (name, info) in sidebarReadings {
            let best = info?["bestDiff"] == nil ? "Not reported" : info?.bestDiff ?? "Not reported"
            let session = info?["bestSessionDiff"] == nil ? "Not reported" : info?.bestSessionDiff ?? "Not reported"
            add(Text("\(name)\nBest: \(best)   ·   Session: \(session)").fleetFont(.subheadline)
                .padding(12).background(.surface, in: RoundedRectangle(cornerRadius: 12)))
        }
        add(Text("Records come from each miner. Share difficulty is not a confirmed block.").fleetFont(.caption))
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
        link.foreground = SidebarStyle(dark: false).brush(0x155F9F)
        page.children.append(link)
        add(Text("Copy the address into a browser to send feedback. Nothing is uploaded by this app.").fleetFont(.caption))
        action("About Hash Fleet", "support.about") { $0.about() }
    }
}
