import Foundation
import HashFleetCore

/// Use only paired counters for a fleet-wide acceptance rate. Individual percentages
/// cannot be averaged: the number of submitted shares differs between miners.
public struct FleetInsights {
    public struct Reading {
        public let signal: Double?
        public let fallback: Bool?
        public let response: Double?
        public let difficulty: Double?
        public let accepted: Int?
        public let rejected: Int?
        public let blocks: Int?
        public let best: String?
        public let session: String?
        public let estimate: FleetEstimate

        init(_ info: MinerInfo?) {
            let pool = info.map { MinerDiagnosticsModel(info: $0).pool }
            let shares = info.map { MinerShareSummary(info: $0) }
            let signalValue = info?["wifiRSSI"]?.doubleValue ?? info?["wifiRssi"]?.doubleValue
            signal = signalValue.flatMap { (-127 ... -1).contains($0) ? $0 : nil }
            fallback = pool?.isUsingFallback
            response = pool?.responseTimeMs
            difficulty = pool?.poolDifficulty
            accepted = shares?.sharesAccepted
            rejected = shares?.sharesRejected
            blocks = info?["blockFound"]?.intValue.flatMap { $0 >= 0 ? $0 : nil }
            best = Self.record(pool?.bestDiff)
            session = Self.record(pool?.bestSessionDiff)
            estimate = FleetEstimate([info])
        }

        /// Firmware may use SI-suffixed difficulty strings. Never relay arbitrary text.
        private static func record(_ text: String?) -> String? {
            guard let text, let last = text.last, text.count <= 32 else { return nil }
            let digits = "kKMGTPE".contains(last) ? String(text.dropLast()) : text
            guard let value = Double(digits), value.isFinite, value >= 0 else { return nil }
            return text
        }
    }

    public let rows: [Reading]
    public let paired: Int
    public let accepted: Double?
    public let rejected: Double?
    public let acceptance: Double?
    public var primary: Int { rows.filter { $0.fallback == false }.count }
    public var fallback: Int { rows.filter { $0.fallback == true }.count }

    public init(_ readings: [MinerInfo?]) {
        let rows = readings.map(Reading.init)
        self.rows = rows
        let pairs = rows.compactMap { row -> (Double, Double)? in
            guard let accepted = row.accepted, let rejected = row.rejected else { return nil }
            return (Double(accepted), Double(rejected))
        }
        paired = pairs.count
        let good = pairs.reduce(0) { $0 + $1.0 }
        let bad = pairs.reduce(0) { $0 + $1.1 }
        accepted = pairs.isEmpty ? nil : good
        rejected = pairs.isEmpty ? nil : bad
        acceptance = good + bad > 0 ? 100 * good / (good + bad) : nil
    }
}

/// Each reported minute has equal weight, even when the user refreshes repeatedly.
/// Missing minutes never inherit watts from a previous observation.
public struct ObservedEnergy {
    public let covered: Int
    public let expected: Int
    public let kWh: Double?

    public init(histories: [SimulatorHistory], now: Date, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: now)
        let minutes = max(0, Int(now.timeIntervalSince(start) / 60))
        expected = minutes * histories.count
        var count = 0
        var wattMinutes = 0.0
        for history in histories {
            var buckets: [Int: (mean: Double, samples: Int)] = [:]
            for point in history.powerPoints where point.date >= start && point.date < now {
                let minute = Int(point.date.timeIntervalSince(start) / 60)
                guard minute < minutes, point.value.isFinite, (0...1e9).contains(point.value) else { continue }
                let previous = buckets[minute] ?? (mean: 0.0, samples: 0)
                let samples = previous.samples + 1
                let mean = previous.mean + (point.value - previous.mean) / Double(samples)
                buckets[minute] = (mean, samples)
            }
            count += buckets.count
            wattMinutes += buckets.values.reduce(0) { $0 + $1.mean }
        }
        covered = count
        kWh = count > 0 ? wattMinutes / 60_000 : nil
    }
}
