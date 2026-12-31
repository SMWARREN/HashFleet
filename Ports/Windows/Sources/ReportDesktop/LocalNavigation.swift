import Foundation
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    func openRoster() {
        guard snapshot == nil else { return }
        do {
            saved = try RosterWorkspace()
            search = ""
            order = .original
            overview()
        } catch {
            overview("Cannot open the local roster. Your saved file was not changed.")
        }
    }

    func localReport(_ workspace: RosterWorkspace) -> FleetReportSnapshot {
        let now = Date()
        let rows = workspace.roster.entries.enumerated().map { index, entry in
            let reading = workspace.readings[entry.id]
            return reportRow(id: index + 1, info: reading?.info ?? MinerInfo(raw: [:]), observed: reading?.observedAt, captured: now)
        }
        return FleetReportSnapshot(capturedAt: now, isDemo: false, miners: rows)
    }

    func refreshLocalList(_ workspace: RosterWorkspace, rows: StackPanel) {
        let visible = workspace.visible(search: search, order: order)
        if visible.isEmpty && !workspace.roster.entries.isEmpty {
            rows.children.append(Text("No matching miners").fleetFont(.caption).native)
        }
        for entry in visible {
            let active = destination == .miner && workspace.selectedID == entry.id
            let title = entry.name + "\n" + entry.baseURL.absoluteString
            let button = control(title, "roster.miner." + entry.id.uuidString, primary: active) { owner in
                owner.saved?.selectedID = entry.id
                owner.overview()
            }
            if active { AutomationProperties.setName(button, title + ", selected") }
            rows.children.append(button)
        }
    }

    func showRoster(_ workspace: RosterWorkspace, message: String?) {
        start(workspace.selection?.name ?? "My miners", message ?? workspace.scopeLabel + " · Manual refresh", route: .miner)
        guard let entry = workspace.selection, let index = workspace.roster.entries.firstIndex(where: { $0.id == entry.id }) else {
            add(Text("No saved miners").fleetFont(.headline, weight: .semibold))
            add(Text("Add a miner by address. Nothing is scanned or refreshed in the background."))
            return
        }
        let capture = localReport(workspace)
        add(Text(entry.baseURL.absoluteString).fleetFont(.caption).foregroundStyle(.secondary))
        let rate = FleetReportSnapshot.formattedHashrate(capture.hashrate.value)
        let power = FleetFormat.measurement(capture.power.value, unit: "W", decimals: 1)
        add(Text("Fleet · \(capture.currentCount) of \(capture.miners.count) fresh at capture").fleetFont(.subheadline, weight: .semibold))
        add(Text("\(rate) (\(capture.hashrate.reporting) reporting) · \(power) (\(capture.power.reporting) reporting)").fleetFont(.caption))
        action("Refresh readings", "roster.refresh", primary: true) {
            $0.readLocal(address: entry.baseURL.absoluteString, name: entry.name, entry: entry)
        }
        var panels: [FrameworkElement] = []
        if workspace.current != nil {
            panels.append(FleetReportMinerPreview(miner: capture.miners[index]).native)
        } else {
            add(Text("No verified reading. Refresh to check this miner.").fleetFont(.subheadline))
        }
        if workspace.current != nil || workspace.histories[entry.id] != nil {
            panels.append(detailPanel {
                if workspace.current != nil { action("Miner diagnostics", "diagnostics") { $0.diagnostics() } }
                if workspace.histories[entry.id] != nil {
                    action("History & mining activity", "history") { $0.history(aggregate: false) }
                    add(Text("History is kept only while My miners is open.").fleetFont(.caption).foregroundStyle(.secondary))
                }
            })
        }
        panels.append(detailPanel {
            if let reading = workspace.current { settingsActions(entry, reading: reading) }
            action("Rename miner", "roster.rename") { $0.editLocal(entry) }
            action("Remove from fleet", "roster.remove") { $0.confirmRemoval(entry) }
        })
        cards(panels, detail: true)
    }

    func field(_ label: String, _ id: String, initial: String = "") -> TextBox {
        let box = TextBox()
        box.header = label
        box.text = initial
        AutomationProperties.setName(box, label)
        AutomationProperties.setAutomationId(box, id)
        page.children.append(box)
        return box
    }

    func editLocal(_ entry: LocalRoster.Entry?) {
        guard let workspace = saved else { return }
        start(entry == nil ? "Add miner" : "Rename miner", workspace.scopeLabel + " · No miner changes")
        let label = field("Local name", "roster.name", initial: entry?.name ?? "")
        let address = entry == nil ? field("Miner address", "roster.address") : nil
        if entry == nil {
            add(Text("Enter a private IPv4 address with an optional port. Use only a trusted network. HTTP is unencrypted.")
                .fleetFont(.subheadline))
            add(Text("This checks one miner and saves its name, address and hardware identifier on this PC. No credentials or settings changes.")
                .fleetFont(.caption).foregroundStyle(.secondary))
        }
        let errorLabel = TextBlock()
        errorLabel.textWrapping = .wrap
        page.children.append(errorLabel)
        action(entry == nil ? "Check and add" : "Save name", "roster.save", primary: true) { owner in
            do {
                let name = try LocalRoster.label(label.text)
                if let entry {
                    try workspace.roster.rename(entry.id, to: name)
                    owner.search = ""
                    owner.overview("Name saved on this PC.")
                } else if let address {
                    let base = try workspace.roster.scope.baseURL(address.text)
                    guard !workspace.roster.entries.contains(where: { $0.baseURL == base }) else { throw RosterError.duplicate }
                    owner.readLocal(address: base.absoluteString, name: name, entry: nil)
                }
            } catch { errorLabel.text = Self.localError(error) }
        }
        action("Cancel", "roster.cancel") { $0.overview() }
    }

    private func confirmRemoval(_ entry: LocalRoster.Entry) {
        start("Remove \(entry.name)?", entry.baseURL.absoluteString)
        add(Text("Only this local entry and its session history will be removed. The miner will not be changed."))
        action("Cancel", "roster.cancel") { $0.overview() }
        action("Remove from this PC", "roster.confirm") { owner in
            do {
                try owner.saved?.remove(entry)
                owner.search = ""
                owner.overview("Removed from this PC.")
            } catch { owner.overview(Self.localError(error)) }
        }
    }

    private static func localError(_ error: Error) -> String {
        switch error {
        case RosterError.name: return "Enter a local name of 1 to 64 characters."
        case RosterError.address: return "Invalid address for this network. No request sent."
        case RosterError.duplicate: return "This address or miner is already saved."
        case RosterError.identity: return "Hardware identity could not be verified. The reading was rejected."
        case RosterError.unavailable: return "No valid miner response. Check the address and retry."
        default: return "Could not save. Reopen My miners and check storage access."
        }
    }

    private func readLocal(address: String, name: String, entry: LocalRoster.Entry?) {
        guard let scope = saved?.roster.scope else { return }
        start(name, "Reading one miner · No settings changes")
        action("Cancel", "roster.cancel") { $0.overview("Result discarded. No changes saved.") }
        guard let dispatcher = page.dispatcherQueue else { return }
        let expected = generation
        Task.detached { [weak self] in
            let result: Result<LocalReading, Error>
            do {
                result = .success(try await LocalReading.read(address: address, scope: scope, expected: entry))
            } catch { result = .failure(error) }
            _ = try? dispatcher.tryEnqueue { [weak self] in
                guard let self, self.generation == expected, let workspace = self.saved else { return }
                do {
                    let reading = try result.get()
                    let target = try entry ?? workspace.roster.add(reading, name: name)
                    workspace.record(reading, for: target)
                    if entry == nil { self.search = "" }
                    self.overview(entry == nil ? "Saved on this PC." : "Hardware identity verified.")
                } catch {
                    if let entry { workspace.readings[entry.id] = nil }
                    self.overview(Self.localError(error))
                }
            }
        }
    }
}
