import Foundation
import ReportCore

/// Only visual choices may be saved here. Launch never resumes network activity,
/// restores a pending edit, or reads a miner roster on behalf of the demo.
private struct DashboardPreferences: Codable {
    let appearance: Int
    let columns: Int
    let essentials: Bool

    private static func file() throws -> URL {
        try RosterWorkspace.storage().directory.appendingPathComponent("display-v1.json")
    }

    static func load() throws -> Self? {
        let file = try file()
        let manager = FileManager.default
        guard manager.fileExists(atPath: file.path) else { return nil }
        let metadata = try manager.attributesOfItem(atPath: file.path)
        guard metadata[.type] as? FileAttributeType == .typeRegular,
              let size = metadata[.size] as? NSNumber, size.intValue <= 1024 else { throw RosterError.storage }
        let choices = try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
        guard (0...2).contains(choices.appearance), (0...3).contains(choices.columns) else { throw RosterError.storage }
        return choices
    }

    func save() throws {
        let file = try Self.file()
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(self).write(to: file, options: .atomic)
    }
}

extension MinerDashboard {
    func restoreDisplay() {
        do {
            guard let choices = try DashboardPreferences.load() else { return }
            appearance = choices.appearance
            preferredColumns = choices.columns
            essentials = choices.essentials
        } catch {
            displayNotice = "Display preferences unavailable. Using defaults."
        }
    }

    func saveDisplay() {
        do {
            try DashboardPreferences(appearance: appearance, columns: preferredColumns, essentials: essentials).save()
            displayNotice = "Display preferences saved on this PC."
        } catch {
            displayNotice = "Could not save display preferences. Changes apply for this session only."
        }
        preferences()
    }
}
