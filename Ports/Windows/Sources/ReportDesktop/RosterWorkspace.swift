import Foundation
import ReportCore

/// A saved fleet is never overlaid on the sample or loopback settings session.
/// Opening, selecting, sorting and renaming entries are entirely offline.
final class RosterWorkspace {
    var roster: LocalRoster
    var selectedID: UUID?
    var watch = FleetWatch()
    var refreshSeconds = 0
    var refreshSummary: String?
    var readings: [UUID: LocalReading] = [:]
    var histories: [UUID: SimulatorHistory] = [:]
    var selection: LocalRoster.Entry? { roster.entries.first { $0.id == selectedID } }
    var current: LocalReading? { selectedID.flatMap { readings[$0] } }
    var scopeLabel: String { roster.scope == .privateLAN ? "Private network" : "Loopback test" }

    static func storage() throws -> (directory: URL, scope: RosterScope) {
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--roster-fixture") {
            guard let token = arguments.dropFirst(flag + 1).first, let id = UUID(uuidString: token) else {
                throw RosterError.storage
            }
            return (FileManager.default.temporaryDirectory.appendingPathComponent("HashFleet-test-" + id.uuidString), .loopbackFixture)
        }
        guard let folder = ProcessInfo.processInfo.environment["LOCALAPPDATA"], !folder.isEmpty else { throw RosterError.storage }
        return (URL(fileURLWithPath: folder, isDirectory: true).appendingPathComponent("HashFleet"), .privateLAN)
    }

    init() throws {
        let storage = try Self.storage()
        let filename = storage.scope == .loopbackFixture ? "miners.json" : "miners-v1.json"
        roster = try LocalRoster(file: storage.directory.appendingPathComponent(filename), scope: storage.scope)
        selectedID = roster.entries.first?.id
    }

    func record(_ reading: LocalReading, for entry: LocalRoster.Entry, select: Bool = true) {
        watch.record(entry.id, info: reading.info, at: reading.observedAt)
        readings[entry.id] = reading
        histories[entry.id, default: SimulatorHistory()].record(reading.info, observedAt: reading.observedAt)
        if select { selectedID = entry.id }
    }

    func remove(_ entry: LocalRoster.Entry) throws {
        try roster.remove(entry.id)
        watch.forget(entry.id)
        refreshSummary = nil
        readings[entry.id] = nil
        histories[entry.id] = nil
        selectedID = roster.entries.first?.id
    }

    func visible(search: String, order: PreviewFleet.Sort) -> [LocalRoster.Entry] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = roster.entries.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) || $0.baseURL.absoluteString.contains(query)
        }
        func value(_ item: LocalRoster.Entry, _ key: String) -> Double { readings[item.id]?.info[key]?.doubleValue ?? -1 }
        switch order {
        case .original: return matches
        case .name: return matches.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .rate: return matches.sorted { value($0, "hashRate") > value($1, "hashRate") }
        case .temperature: return matches.sorted { value($0, "temp") > value($1, "temp") }
        }
    }
}
