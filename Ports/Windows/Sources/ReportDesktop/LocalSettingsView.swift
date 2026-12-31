import Foundation
import ReportCore
import SwiftUI
import WinUI

extension MinerDashboard {
    func settingsActions(_ entry: LocalRoster.Entry, reading: LocalReading) {
        guard reading.coolingTarget != nil || !reading.editableSlots.isEmpty else { return }
        add(Text("Cooling & pool settings").fleetFont(.headline, weight: .semibold))
        guard reading.canReview else {
            add(Text("Refresh this miner to review changes."))
            return
        }
        if let target = reading.coolingTarget {
            add(Text("Cooling target: \(target) °C").fleetFont(.subheadline))
            action("Review automatic cooling", "settings.cooling") { $0.editCooling(entry, target: target) }
        }
        for slot in reading.editableSlots {
            action("Review SV1 pool slot \(slot)", "settings.pool.\(slot)") { $0.editPool(entry, slot: slot) }
        }
    }

    private func editCooling(_ entry: LocalRoster.Entry, target: Int) {
        start("Automatic cooling", entry.name + " · " + entry.baseURL.absoluteString)
        let input = field("Target temperature (35–66 °C)", "settings.target", initial: String(target))
        let warning = "Enables automatic fan control. Check hardware limits first. The permitted input range is not a safety recommendation."
        reviewActions(entry, warning: warning) { .automatic(target: input.text) }
    }

    private func editPool(_ entry: LocalRoster.Entry, slot: Int) {
        start("Replace pool slot \(slot)", entry.name + " · " + entry.baseURL.absoluteString)
        let server = field("SV1 server", "settings.server")
        let port = field("Port", "settings.port")
        let worker = field("Worker", "settings.worker")
        reviewActions(entry, warning: SettingsEdit.replacementNotice) {
            .pool(slot: slot, server: server.text, port: port.text, worker: worker.text)
        }
    }

    private func reviewActions(_ entry: LocalRoster.Entry, warning: String, edit: @escaping () -> SettingsEdit) {
        add(Text(warning).fleetFont(.subheadline).foregroundStyle(.warning))
        let reason = TextBlock()
        reason.textWrapping = .wrap
        page.children.append(reason)
        action("Cancel", "settings.cancel") { $0.overview("Cancelled. Nothing sent.") }
        action("I understand the risks. Review changes", "settings.review") { owner in
            guard let workspace = owner.saved, workspace.selection == entry, let reading = workspace.current else { return }
            do {
                let review = try SettingsReview(entry: entry, scope: workspace.roster.scope, reading: reading, edit: edit())
                owner.confirmSettings(entry, review: review, warning: warning)
            } catch SettingsError.stale {
                owner.overview("Refresh this miner to review changes. Nothing sent.")
            } catch SettingsError.unchanged {
                reason.text = "These settings are already in use. Nothing sent."
            } catch {
                reason.text = "Check your entries. Nothing sent."
            }
        }
    }

    private func confirmSettings(_ entry: LocalRoster.Entry, review: SettingsReview, warning: String) {
        start("Review changes to \(entry.name)", entry.baseURL.absoluteString)
        add(Text(review.request).fleetFont(.subheadline))
        add(Text(warning).fleetFont(.subheadline).foregroundStyle(.warning))
        if entry.baseURL.scheme == "http" {
            add(Text("This sends unencrypted HTTP on your local network. Use a trusted network only."))
        }
        action("Cancel", "settings.cancel") { $0.overview("Cancelled. Nothing sent.") }
        action("Apply to miner", "settings.apply", primary: true) { $0.applySettings(entry, review: review) }
    }

    private func applySettings(_ entry: LocalRoster.Entry, review: SettingsReview) {
        guard saved?.selection == entry, let dispatcher = page.dispatcherQueue else { return }
        start(entry.name, "Checking identity, applying and verifying the reviewed settings…")
        let expected = generation
        Task.detached { [weak self] in
            let result: Result<LocalReading, Error>
            do {
                result = .success(try await review.apply())
            } catch { result = .failure(error) }
            _ = try? dispatcher.tryEnqueue { [weak self] in
                guard let self, generation == expected, let workspace = saved, workspace.selection == entry else { return }
                do {
                    workspace.record(try result.get(), for: entry)
                    overview("Settings verified on the miner.")
                } catch SettingsError.unconfirmed {
                    workspace.readings[entry.id] = nil
                    overview("Outcome unknown. Refresh and check this miner before retrying.")
                } catch SettingsError.unchanged {
                    overview("These settings are already in use. Nothing sent.")
                } catch {
                    workspace.readings[entry.id] = nil
                    overview("Identity or settings could not be reverified. Nothing sent. Refresh this miner.")
                }
            }
        }
    }
}
