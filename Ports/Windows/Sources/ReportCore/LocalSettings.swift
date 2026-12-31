import Foundation
import HashFleetCore

/// Sanitized capabilities, never encoded into the roster or captured in trend samples.
struct EditableSettings: Sendable {
    struct Cooling: Sendable, Equatable {
        let automatic: Bool
        let target: Int
    }
    let cooling: Cooling?
    let slots: [Int]
    // Session-only change detector for the full replacement scope. Never retain
    // passwords or workers. Actual readback checks every submitted visible field.
    let poolRevision: Int?

    init(_ raw: [String: JSONValue], sanitized: MinerInfo) {
        guard sanitized["boardVersion"] != nil, sanitized["version"] != nil else {
            cooling = nil
            slots = []
            poolRevision = nil
            return
        }
        if case .integer(let target) = raw["temptarget"], (35...66).contains(target),
           let flag = raw["autofanspeed"], [.integer(0), .integer(1), .bool(true), .bool(false)].contains(flag) {
            cooling = Cooling(automatic: flag == .integer(1) || flag == .bool(true), target: Int(target))
        } else {
            cooling = nil
        }
        slots = Self.supportedPools(raw["pools"]).keys.sorted()
        poolRevision = slots.isEmpty ? nil : raw["pools"]?.hashValue
    }

    static func supportedPools(_ value: JSONValue?) -> [Int: [String: JSONValue]] {
        guard case .array(let pools) = value, (1...8).contains(pools.count) else { return [:] }
        var slots: [Int: [String: JSONValue]] = [:]
        var seen = Set<Int>()
        let indexed = pools.contains { if case .object(let row) = $0 { return row["id"] != nil }; return false }
        for (index, pool) in pools.enumerated() {
            guard case .object(let row) = pool else { return [:] }
            let slot: Int
            if indexed {
                guard case .integer(let number) = row["id"], (0...7).contains(number) else { return [:] }
                slot = Int(number)
            } else {
                slot = index
            }
            guard seen.insert(slot).inserted else { return [:] }
            guard row["stratumProtocol"] == .string("SV1"),
                  case .string(let server) = row["stratumURL"], !server.isEmpty,
                  case .integer(let port) = row["stratumPort"], (1...65_535).contains(port),
                  case .string(let user) = row["stratumUser"], !user.isEmpty else { continue }
            slots[slot] = row
        }
        return slots
    }
}

public extension LocalReading {
    var coolingTarget: Int? { settings.cooling?.target }
    var editableSlots: [Int] { settings.slots }
    var canReview: Bool { captured.duration(to: .now) < .seconds(120) }
}

public enum SettingsError: Error { case invalid, stale, unchanged, unconfirmed }

public enum SettingsEdit: Sendable {
    case automatic(target: String)
    case pool(slot: Int, server: String, port: String, worker: String)

    public static let replacementNotice = MinerTuningPoolDraft.replacementNotice

    fileprivate func payload() throws -> JSONValue {
        switch self {
        case .automatic(let target):
            return try MinerTuningDraft.coolingPayload(automatic: true, manualSpeed: "", target: target)
        case let .pool(slot, server, port, worker):
            guard server.utf8.allSatisfy({ (33...126).contains($0) && ![47, 58, 64, 92].contains($0) }),
                  worker.utf8.allSatisfy({ (33...126).contains($0) }) else { throw SettingsError.invalid }
            let draft = MinerTuningPoolDraft(slot: slot, server: server, port: port, user: worker,
                                             stratumProtocol: "SV1", replacePassword: false, password: "")
            return try draft.payload(replacementAcknowledged: true)
        }
    }
}

/// There is no general-purpose write method. Both the route and the bytes on
/// the wire come from the exact packet displayed by the confirmation screen.
struct SettingsPacket: Sendable {
    let url: URL
    let method: String
    let body: Data
    private let fields: [String: JSONValue]
    private let slot: Int?

    fileprivate init(_ edit: SettingsEdit, reading: LocalReading) throws {
        guard case .object(let fields) = try edit.payload() else { throw SettingsError.invalid }
        self.fields = fields
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        body = try encoder.encode(fields)
        switch edit {
        case .automatic:
            guard let cooling = reading.settings.cooling else { throw SettingsError.invalid }
            guard !cooling.automatic || fields["temptarget"] != .integer(Int64(cooling.target)) else {
                throw SettingsError.unchanged
            }
            slot = nil
            method = "PATCH"
            url = reading.baseURL.appendingPathComponent("api/system")
        case .pool(let index, _, _, _):
            guard reading.editableSlots.contains(index) else { throw SettingsError.invalid }
            slot = index
            method = "PUT"
            url = reading.baseURL.appendingPathComponent("api/system/pools/\(index)")
        }
    }

    func unchanged(_ old: LocalReading, _ fresh: LocalReading) -> Bool {
        if slot != nil { return old.settings.poolRevision == fresh.settings.poolRevision }
        return old.settings.cooling == fresh.settings.cooling
    }

    func matches(_ reading: LocalReading, bytes: Data) throws -> Bool {
        guard let slot else {
            guard let cooling = reading.settings.cooling else { return false }
            return cooling.automatic && fields["temptarget"] == .integer(Int64(cooling.target))
        }
        let info = try JSONDecoder().decode(MinerInfo.self, from: bytes)
        guard let pool = EditableSettings.supportedPools(info["pools"])[slot] else { return false }
        return fields.allSatisfy { key, value in key == "stratumPassword" || pool[key] == value }
    }
}

public actor SettingsReview {
    private let before: LocalReading
    private let entry: LocalRoster.Entry
    private let packet: SettingsPacket
    private var used = false
    public nonisolated let request: String

    public init(entry: LocalRoster.Entry, scope: RosterScope, reading: LocalReading, edit: SettingsEdit) throws {
        guard try scope.baseURL(entry.baseURL.absoluteString) == reading.baseURL, entry.baseURL == reading.baseURL,
              entry.expectedMAC == reading.identity, reading.canReview else { throw SettingsError.stale }
        self.entry = entry
        before = reading
        let change = try SettingsPacket(edit, reading: reading)
        packet = change
        guard let json = String(data: change.body, encoding: .utf8) else { throw SettingsError.invalid }
        request = "\(change.method) \(change.url.absoluteString)\n\(json)"
    }

    private func validated(_ bytes: Data) throws -> LocalReading {
        let fresh = try LocalReading(bytes, baseURL: entry.baseURL, expected: entry)
        guard fresh.info["boardVersion"] == before.info["boardVersion"], fresh.info["version"] == before.info["version"] else {
            throw SettingsError.stale
        }
        return fresh
    }

    public func apply() async throws -> LocalReading {
        try await apply(read: { try await InfoRequest.fetch($0) }, send: { try await InfoRequest.send($0) })
    }

    func apply(read: (URL) async throws -> Data, send: (SettingsPacket) async throws -> Void) async throws -> LocalReading {
        // Consume before the first suspension, including failures and double clicks.
        guard !used, before.canReview, !Task.isCancelled else { throw SettingsError.stale }
        used = true
        let url = entry.baseURL.appendingPathComponent("api/system/info")
        let data = try await read(url)
        let fresh = try validated(data)
        guard packet.unchanged(before, fresh), before.canReview, !Task.isCancelled else { throw SettingsError.stale }
        guard try !packet.matches(fresh, bytes: data) else { throw SettingsError.unchanged }
        do {
            try await send(packet)
            let bytes = try await read(url)
            let updated = try validated(bytes)
            guard try packet.matches(updated, bytes: bytes) else { throw SettingsError.unconfirmed }
            return updated
        } catch {
            // Never automatically resend after an ambiguous network failure.
            throw SettingsError.unconfirmed
        }
    }
}
