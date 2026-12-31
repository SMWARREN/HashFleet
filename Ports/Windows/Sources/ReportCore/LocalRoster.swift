import Foundation
import HashFleetCore

public enum RosterError: Error { case address, name, duplicate, identity, unavailable, storage }

/// The disposable UI test cannot use private addresses or open the real roster.
public enum RosterScope: Sendable {
    case privateLAN
    case loopbackFixture

    public func baseURL(_ address: String) throws -> URL {
        let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let device = MinerDevice(name: "Miner", address: text)
        guard let url = try? device.validatedURL(), let host = url.host else { throw RosterError.address }
        // Validate the original spelling too. Some URL implementations expand
        // shortened, hexadecimal or octal addresses before exposing their host.
        let authority = text.components(separatedBy: "://").last?.split(separator: "/").first
        guard authority?.split(separator: ":").first.map(String.init) == host else { throw RosterError.address }
        switch self {
        case .privateLAN:
            guard FleetScheduledCheckTarget.validBaseURL(url) else { throw RosterError.address }
        case .loopbackFixture:
            guard url.absoluteString == "http://127.0.0.1:18388" else { throw RosterError.address }
        }
        return url
    }
}

/// Only user-entered display names, canonical addresses, UUIDs and device pins
/// are stored. Neither raw replies nor the demo and simulator histories persist.
public struct LocalRoster {
    public typealias Entry = FleetScheduledCheckTarget
    public let scope: RosterScope
    public private(set) var entries: [Entry]
    private let file: URL

    public init(file: URL, scope: RosterScope) throws {
        self.file = file
        self.scope = scope
        entries = try Self.load(file)
        try validate(entries)
    }

    private static func load(_ file: URL) throws -> [Entry] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: file.path) else { return [] }
        let metadata = try manager.attributesOfItem(atPath: file.path)
        guard metadata[.type] as? FileAttributeType == .typeRegular,
              let size = metadata[.size] as? NSNumber, size.intValue <= 131_072 else { throw RosterError.storage }
        return try JSONDecoder().decode([Entry].self, from: Data(contentsOf: file))
    }

    private func validate(_ miners: [Entry]) throws {
        guard miners.count <= 64 else { throw RosterError.storage }
        var identities = Set<String>()
        var urls = Set<String>()
        var ids = Set<UUID>()
        for entry in miners {
            let base = try scope.baseURL(entry.baseURL.absoluteString)
            guard base.absoluteString == entry.baseURL.absoluteString,
                  Entry.normalizedMAC(entry.expectedMAC) == entry.expectedMAC,
                  try Self.label(entry.name) == entry.name else { throw RosterError.storage }
            guard identities.insert(entry.expectedMAC).inserted, urls.insert(base.absoluteString).inserted,
                  ids.insert(entry.id).inserted else { throw RosterError.duplicate }
        }
    }

    private mutating func save(_ miners: [Entry]) throws {
        try validate(miners)
        // Do not replace corrupted data or silently undo another window's edits.
        guard try Self.load(file) == entries else { throw RosterError.storage }
        let bytes = try JSONEncoder().encode(miners)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try bytes.write(to: file, options: .atomic)
        entries = miners
    }

    // One local recovery point beside this roster, never in Documents or the
    // report export. Fixtures and normal installs cannot see each other's file.
    private var backupFile: URL { file.appendingPathExtension("backup") }

    public func backupEntries() throws -> [Entry] {
        let previous = try Self.load(backupFile)
        try validate(previous)
        return previous
    }

    public func createBackup(replacing reviewed: [Entry]) throws {
        guard !entries.isEmpty, try Self.load(file) == entries, try backupEntries() == reviewed else { throw RosterError.storage }
        let data = try JSONEncoder().encode(entries)
        try data.write(to: backupFile, options: reviewed.isEmpty ? .withoutOverwriting : .atomic)
    }

    // Restore missing devices only. Existing names, pins and addresses always
    // win. Reject a conflicting identity instead of partially merging a file.
    public mutating func restoreMissing(from reviewed: [Entry]) throws {
        guard !reviewed.isEmpty, try backupEntries() == reviewed else { throw RosterError.storage }
        let additions = reviewed.filter { candidate in
            !entries.contains { $0.expectedMAC == candidate.expectedMAC && $0.baseURL == candidate.baseURL }
        }
        try save(entries + additions)
    }

    public static func label(_ value: String) throws -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed == Entry.safeName(trimmed) else { throw RosterError.name }
        return trimmed
    }

    public mutating func add(_ reading: LocalReading, name: String) throws -> Entry {
        let entry = Entry(id: UUID(), name: try Self.label(name), baseURL: reading.baseURL, expectedMAC: reading.identity)
        try save(entries + [entry])
        return entry
    }

    public mutating func rename(_ id: UUID, to name: String) throws {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { throw RosterError.storage }
        var updated = entries
        updated[index].name = try Self.label(name)
        try save(updated)
    }

    public mutating func remove(_ id: UUID) throws {
        guard entries.contains(where: { $0.id == id }) else { throw RosterError.storage }
        try save(entries.filter { $0.id != id })
    }
}
