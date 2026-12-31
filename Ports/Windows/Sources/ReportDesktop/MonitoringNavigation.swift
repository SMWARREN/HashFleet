import Foundation
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    func refreshFleet(after seconds: Int = 0) {
        guard destination == .dashboard, let saved, !saved.roster.entries.isEmpty,
              let dispatcher = page.dispatcherQueue else { return }
        refreshJob?.cancel()
        let entries = saved.roster.entries
        let scope = saved.roster.scope
        if seconds == 0 {
            start("Refreshing My miners", "Reading saved miners only. No settings changes.")
            action("Cancel", "refresh.cancel") { $0.dashboard() }
        }
        let ticket = generation
        refreshJob = Task.detached { [weak self] in
            if seconds > 0 {
                do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            let results = await RosterRefresh.run(entries, scope: scope)
            guard !Task.isCancelled, results.count == entries.count else { return }
            _ = try? dispatcher.tryEnqueue { [weak self] in
                guard let self, self.generation == ticket, let current = self.saved, current.roster.entries == entries else { return }
                let targets = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
                var count = 0
                for result in results {
                    guard let target = targets[result.id] else { continue }
                    if let reading = result.reading {
                        current.record(reading, for: target, select: false)
                        count += 1
                    } else {
                        current.readings[target.id] = nil
                        current.watch.record(target.id, info: nil, at: Date())
                    }
                }
                let time = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .medium)
                current.refreshSummary = "\(count) of \(entries.count) verified at \(time)"
                self.dashboard()
            }
        }
    }

    func monitoringRow(_ roster: RosterWorkspace) {
        let label = roster.refreshSeconds == 0 ? "Manual refresh" : "Every \(roster.refreshSeconds)s on Overview"
        let text = sidebarStyle.copyText((roster.refreshSummary ?? "Last verified readings") + " · " + label, secondary: true)
        let refresh = control("Refresh all", "dashboard.refresh") { $0.refreshFleet() }
        sidebarStyle.flat(refresh, content: sidebarStyle.label("Refresh all", bold: true), active: true, height: 34)
        page.children.append(sidebarStyle.row(text, trailing: refresh))
        if let event = roster.watch.events.first, let name = roster.roster.entries.first(where: { $0.id == event.id })?.name {
            let time = DateFormatter.localizedString(from: event.time, dateStyle: .none, timeStyle: .short)
            let title = "Activity · \(time) · \(name) · \(event.kind.rawValue)"
            action(title, "dashboard.activity") { $0.activityPage() }
        }
        if roster.refreshSeconds > 0 { refreshFleet(after: roster.refreshSeconds) }
    }

    func activityPage(_ notice: String? = nil) {
        start("Activity & alerts", notice ?? (saved == nil ? "Demo fleet · Simulated readings" : "My miners · This session"), route: .activity)
        action("Overview", "activity.overview") { $0.dashboard() }
        guard let saved else {
            add(Text("Samples never trigger alerts. Choose a miner to explore its hourly activity."))
            for miner in fleet.miners {
                guard let history = fleet.history(for: miner, window: "15m") else { continue }
                action(miner.name + " · " + history.activity, "activity.sample.\(miner.id)") { owner in
                    owner.selected = miner
                    owner.history(aggregate: false)
                }
            }
            return
        }
        add(Text("In-app alerts").fleetFont(.headline, weight: .semibold))
        add(Text("Temperature and power alerts appear here and on Overview after a verified reading. No device settings change. No background checks."))
        if let limits = saved.watch.limits {
            add(Text("Alert at \(limits.celsius) °C or \(limits.watts) W per miner"))
            action("Turn off thresholds", "alerts.off") { owner in
                saved.watch.limits = nil
                owner.activityPage("Thresholds disabled.")
            }
        }
        action("Set alert thresholds", "alerts.edit") { $0.alertSettings() }
        add(Text("Recent activity").fleetFont(.headline, weight: .semibold))
        if saved.watch.events.isEmpty { add(Text("No checks yet. Refresh your saved miners on Overview.")) }
        for (index, event) in saved.watch.events.enumerated() {
            guard let entry = saved.roster.entries.first(where: { $0.id == event.id }) else { continue }
            let time = DateFormatter.localizedString(from: event.time, dateStyle: .short, timeStyle: .medium)
            action("\(entry.name) · \(event.kind.rawValue)\n\(time)", "activity.event.\(index)") { owner in
                saved.selectedID = entry.id
                owner.overview()
            }
        }
    }

    private func alertSettings() {
        guard let saved else { return }
        start("Set alert thresholds", "For this session only. These are not miner targets or safety limits.")
        let temp = field("Chip temperature in °C (1–150)", "alerts.temperature", initial: saved.watch.limits.map { String($0.celsius) } ?? "")
        let power = field("Power in W (1–100000)", "alerts.power", initial: saved.watch.limits.map { String($0.watts) } ?? "")
        let error = sidebarStyle.copyText("")
        page.children.append(error)
        action("Save alerts", "alerts.save", primary: true) { owner in
            guard let celsius = Int(temp.text), let watts = Int(power.text), let limits = FleetWatch.Limits(celsius: celsius, watts: watts) else {
                error.text = "Enter a whole number in each range."
                return
            }
            saved.watch.limits = limits
            owner.activityPage("Alerts saved. Refresh to check the next readings.")
        }
        action("Cancel", "alerts.cancel") { $0.activityPage() }
    }
}
