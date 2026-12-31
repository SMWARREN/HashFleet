import ReportCore
import SwiftUI

extension MinerDashboard {
    func backup(_ result: String? = nil) {
        start("Backup & Restore", result ?? "Windows · Local roster only", route: .backup)
        action("Back to dashboard", "back") { $0.backToDashboard() }
        add(Text("Keep one recovery copy on this PC with saved names, addresses and hardware identifiers. " +
                 "Readings, credentials and device settings are not included. This is not an Apple backup."))
        guard let saved else {
            add(Text("The demo fleet is separate from your saved roster."))
            action("Open My miners", "backup.open") { $0.openRoster() }
            return
        }
        do {
            let previous = try saved.roster.backupEntries()
            add(Text("Saved miners: \(saved.roster.entries.count)   ·   In backup: \(previous.count)").fleetFont(.headline))
            if !saved.roster.entries.isEmpty {
                action("Review backup", "backup.create") { $0.reviewBackup(previous, restore: false) }
            }
            if !previous.isEmpty {
                action("Review restore", "backup.restore") { $0.reviewBackup(previous, restore: true) }
            } else if saved.roster.entries.isEmpty {
                add(Text("No local backup yet. Add a miner to get started."))
            }
        } catch {
            add(Text("Could not validate the recovery copy. No files were changed."))
        }
    }

    private func reviewBackup(_ previous: [LocalRoster.Entry], restore: Bool) {
        guard let saved else { return }
        let title = restore ? "Restore missing miners" : previous.isEmpty ? "Create backup" : "Replace backup"
        start(title, "Local files only · No miner requests")
        action("Cancel", "backup.cancel") { $0.backup() }
        add(Text(restore ? "Keep current miners and names. Conflicting hardware identities will cancel the restore."
                 : "This will save the roster below, replacing any previous recovery copy on this PC."))
        for entry in restore ? previous : saved.roster.entries {
            add(Text(entry.name + "   ·   " + entry.baseURL.absoluteString).fleetFont(.subheadline))
        }
        action(title, "backup.confirm", primary: true) { owner in
            do {
                if restore {
                    try saved.roster.restoreMissing(from: previous)
                    if saved.selectedID == nil { saved.selectedID = saved.roster.entries.first?.id }
                    owner.search = ""
                    owner.backup("Restore complete. Existing miners kept.")
                } else {
                    try saved.roster.createBackup(replacing: previous)
                    owner.backup("Local backup saved.")
                }
            } catch {
                owner.backup("Cannot save. Check for a changed roster, a conflicting miner or a storage error.")
            }
        }
    }
}
