import Foundation
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    // Use the real lesson order and titles. Explain the native routes rather
    // than instructing a Windows user to swipe an iPhone or enable push.
    func guide(_ index: Int = 0, practiceDGB: Bool = false) {
        let steps = essentials ? FleetGuidedDemoStep.essentials : FleetGuidedDemoStep.all
        guard saved == nil, snapshot == nil, steps.indices.contains(index), let miner = fleet.miners.first else { return }
        let step = steps[index]
        start("Guided demo", "Sample data only · Lesson \(index + 1) of \(steps.count)", route: .guide)
        page.children.append(sidebarStyle.section(step.title, size: 22))
        switch step.id {
        case "history":
            add(Text("Choose 1m, 1h or 5h on Overview. History also shows power. Gaps mean there was no reading."))
            if let trend = fleet.trend(window: "1m") { add(Text(trend.summary)) }
        case "openMiner", "cooling", "minerSettings", "pools":
            add(Text("Choose a miner in the sidebar to see conditions, diagnostics and shares. Saved miners offer review before cooling or pool changes. Samples never send changes."))
            let cards = DetailCards(miner.detail(observed: fleet.capturedAt), owner: self).elements(style: sidebarStyle)
            if let card = step.id == "pools" ? cards.last : cards.first { page.children.append(card) }
        case "openCoins", "chooseDGB", "coinResult":
            add(Text("Practice changing the difficulty used for solo odds. This does not switch a pool or contact a service."))
            action(practiceDGB ? "Practice coin: DGB" : "Practice coin: BTC", "guide.coin") { $0.guide(index, practiceDGB: !practiceDGB) }
            if let p = fleet.probability(difficulty: practiceDGB ? 3e10 : 1.2e14, days: 1) {
                add(Text(String(format: "Sample 24-hour chance: %.5g%%", p * 100)))
            }
        case "openEnergy", "energy":
            add(Text("Energy & Efficiency estimates cost at constant power. Recorded usage and projections are different."))
            if let kWh = fleet.kWhPerDay { add(Text(String(format: "Sample power · %.3f kWh/day", kWh))) }
        case "openReports", "previewReport", "pdf":
            add(Text("Reports & Export replaces miner names with numbers. Review the preview before saving to Documents."))
            let row = reportRow(id: miner.id, info: miner.info, observed: fleet.capturedAt, captured: fleet.capturedAt)
            page.children.append(FleetReportMinerPreview(miner: row).native)
        case "openAlerts", "alerts":
            add(Text("Choose Activity & alerts in My miners to set in-app temperature and power thresholds for new readings. Demo data never triggers alerts."))
        case "openPreferences", "appearance", "dashboardView":
            add(Text("Open App settings to choose light or dark, set maximum columns, and switch between Essentials and Full View."))
        default:
            page.children.append(hero(dashboardRows()))
            add(Text("Select Overview to explore readings or choose + to add your own miner when you are ready."))
        }
        action(index + 1 == steps.count ? "Done" : "Next", "guide.next", primary: true) { owner in
            if index + 1 == steps.count { owner.dashboard() } else { owner.guide(index + 1, practiceDGB: practiceDGB) }
        }
        if index > 0 { action("Previous", "guide.previous") { $0.guide(index - 1, practiceDGB: practiceDGB) } }
        action("Exit guide", "guide.exit") { $0.dashboard() }
    }
}
