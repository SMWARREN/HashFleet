import Foundation
import HashFleetCore

/// This is deliberately not a device setting. Alerts only describe individual
/// observed transitions, never the state of a miner that has not been checked.
public struct FleetWatch {
    public enum Kind: String, Sendable {
        case first = "First verified reading"
        case unavailable = "Reading unavailable or identity changed"
        case returned = "Connection verified again"
        case hot = "Temperature reached the alert threshold"
        case cool = "Temperature below the alert threshold"
        case highPower = "Power reached the alert threshold"
        case normalPower = "Power below the alert threshold"
        case stopped = "Zero hashrate reported"
        case hashing = "Hashing resumed"
        case fallback = "Fallback pool in use"
        case primary = "Primary pool in use"
        case restart = "Reported uptime decreased"
        case best = "New best share"
        case block = "Block counter increased"
    }

    public struct Event: Equatable, Sendable {
        public let id: UUID
        public let time: Date
        public let kind: Kind
    }

    public struct Limits: Equatable, Sendable {
        public let celsius: Int
        public let watts: Int

        public init?(celsius: Int, watts: Int) {
            guard (1...150).contains(celsius), (1...100_000).contains(watts) else { return nil }
            self.celsius = celsius
            self.watts = watts
        }
    }

    private struct State {
        var online: Bool?
        var hot: Bool?
        var highPower: Bool?
        var stopped: Bool?
        var fallback: Bool?
        var uptime: Double?
        var best: Double?
        var blocks: Double?
        var time = Date.distantPast
    }

    public private(set) var events: [Event] = []
    private var states: [UUID: State] = [:]
    public var limits: Limits? {
        didSet {
            guard limits != oldValue else { return }
            for id in Array(states.keys) {
                states[id]?.hot = nil
                states[id]?.highPower = nil
            }
        }
    }

    public init() {}

    public mutating func forget(_ id: UUID) {
        states[id] = nil
        events.removeAll { $0.id == id }
    }

    public mutating func record(_ id: UUID, info: MinerInfo?, at time: Date) {
        var state = states[id] ?? State()
        guard time.timeIntervalSince1970.isFinite, time > state.time else { return }
        state.time = time
        var changes: [Kind] = []
        if let info {
            if state.online != true { changes.append(state.online == nil ? .first : .returned) }
            state.online = true
            Self.update(&state, info: info, limits: limits, changes: &changes)
        } else {
            if state.online != false { changes.append(.unavailable) }
            state.online = false
        }
        states[id] = state
        events.insert(contentsOf: changes.map { Event(id: id, time: time, kind: $0) }, at: 0)
        if events.count > 128 { events.removeLast(events.count - 128) }
    }

    private static func update(_ state: inout State, info: MinerInfo, limits: Limits?, changes: inout [Kind]) {
        func transition(_ previous: inout Bool?, _ current: Bool, _ enter: Kind, _ leave: Kind) {
            if current && previous != true { changes.append(enter) }
            if !current && previous == true { changes.append(leave) }
            previous = current
        }
        if let limits {
            if let temp = TrendMetric.temperature.reading(info) {
                transition(&state.hot, temp >= Double(limits.celsius), .hot, .cool)
            }
            if let watts = TrendMetric.power.reading(info) {
                transition(&state.highPower, watts >= Double(limits.watts), .highPower, .normalPower)
            }
        }
        if let rate = TrendMetric.hashrate.reading(info) { transition(&state.stopped, rate == 0, .stopped, .hashing) }
        if let fallback = info["isUsingFallbackStratum"]?.boolValue { transition(&state.fallback, fallback, .fallback, .primary) }
        func number(_ key: String) -> Double? {
            guard let value = info[key]?.doubleValue, value.isFinite, value >= 0 else { return nil }
            return value
        }
        if let uptime = number("uptimeSeconds") {
            if let previous = state.uptime, uptime < previous { changes.append(.restart) }
            state.uptime = uptime
        }
        if let best = number("bestDiff") {
            if let previous = state.best, best > previous { changes.append(.best) }
            state.best = max(state.best ?? 0, best)
        }
        if let blocks = number("blockFound") {
            if let previous = state.blocks, blocks > previous { changes.append(.block) }
            state.blocks = blocks
        }
    }
}

/// Each batch is limited to saved, pinned targets. Never discovers or modifies hardware.
public enum RosterRefresh {
    public struct Result: Sendable {
        public let id: UUID
        public let reading: LocalReading?
    }

    public static func run(_ entries: [LocalRoster.Entry], scope: RosterScope) async -> [Result] {
        await collect(entries) { target in
            try? await LocalReading.read(address: target.baseURL.absoluteString, scope: scope, expected: target)
        }
    }

    static func collect(_ targets: [LocalRoster.Entry], read: @escaping @Sendable (LocalRoster.Entry) async -> LocalReading?) async -> [Result] {
        await withTaskGroup(of: Result.self) { group in
            var next = targets.makeIterator()
            func enqueue() {
                guard !Task.isCancelled, let target = next.next() else { return }
                group.addTask { Result(id: target.id, reading: await read(target)) }
            }
            for _ in 0..<4 { enqueue() }
            var results: [Result] = []
            for await result in group {
                if Task.isCancelled { group.cancelAll(); return [] }
                results.append(result)
                enqueue()
            }
            return results
        }
    }
}
