import Foundation
import HashFleetCore

// The shared demo generator also serves Apple-only screenshot switches.
// This port always uses the regular offline fixture.
enum NumberFirstPreview {
    static let minerDetail = false
    static let cooling = false
    static let tuning = false
    static let settingsHub = false
    static let sampleFirmwareVersion = "v0.0.1"
}

/// An immutable demo session. Search and ordering affect navigation only, never
/// the IDs, export order, totals, or time origin of the underlying capture.
public struct PreviewFleet {
    public struct Miner: Identifiable {
        public let id: Int
        public let name: String
        public let info: MinerInfo
        fileprivate let series: MinerHistorySeries

        public var rate: Double? { FleetMetricTotal.reading(info, keys: FleetTotals.hashrateKeys) }
        public var shares: [(String, String)] {
            MinerShareSummary(info: info).metrics.map { ($0.title, $0.value) }
        }
    }

    public enum Sort: String, CaseIterable {
        case original = "Fleet order"
        case name = "Name"
        case rate = "Hashrate"
        case temperature = "Temperature"
    }

    private let fleetHashrates: [HashratePoint]
    public let miners: [Miner]
    public let capturedAt: Date
    public let hashrate: Double?
    public let watts: Double?
    public let efficiency: Double?
    public var kWhPerDay: Double? { watts.map { $0 * 24 / 1_000 } }

    public init() {
        let devices = DemoFleet.devices
        let snapshots = DemoFleet.snapshots(for: devices, historyMode: .mixedHourly)
        let readings = devices.compactMap { snapshots[$0.id] }
        let totals = FleetTotals(snapshots: readings)
        capturedAt = readings.compactMap(\.updatedAt).max() ?? Date()
        hashrate = totals.hashrate.hasReading ? totals.hashrate.value : nil
        watts = totals.power.hasReading ? totals.power.value : nil
        efficiency = totals.efficiency.value
        let roster: [Miner] = devices.enumerated().compactMap { index, device in
            guard let snapshot = snapshots[device.id], let info = snapshot.info else { return nil }
            let history = MinerHistorySeries(id: device.id, name: device.name, points: snapshot.history)
            return Miner(id: index + 1, name: device.name, info: Self.filtered(info), series: history)
        }
        miners = roster
        // Align and sum the immutable capture once. Repeating the shared model's
        // dictionary reduction per window can change the last bit of the same
        // reading when Swift chooses a different iteration order.
        let histories = roster.map(\.series)
        fleetHashrates = FleetHistoryAggregation.segments(histories: histories, expectedIDs: histories.map(\.id))
            .flatMap(\.points)
    }

    // Do not expose addresses, configuration dictionaries, worker identifiers
    // or credential fields from the richer sample payload to the desktop.
    private static func filtered(_ info: MinerInfo) -> MinerInfo {
        let fields: Set<String> = [
            "hashRate", "power", "temp", "vrTemp", "fanspeed", "fanrpm", "voltage", "frequency", "coreVoltage",
            "temptarget", "autofanspeed", "sharesAccepted", "sharesRejected", "uptimeSeconds", "version", "wifiRSSI",
            "ASICModel", "asicCount", "statsFrequency", "bestDiff", "bestSessionDiff", "isUsingFallbackStratum"
        ]
        return MinerInfo(raw: info.raw.filter { fields.contains($0.key) })
    }

    public func visible(search: String, order: Sort) -> [Miner] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = miners.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }
        switch order {
        case .original: return matches
        case .name: return matches.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .rate: return matches.sorted { ($0.rate ?? -1) > ($1.rate ?? -1) }
        case .temperature: return matches.sorted { ($0.info["temp"]?.doubleValue ?? -1) > ($1.info["temp"]?.doubleValue ?? -1) }
        }
    }

    public func probability(difficulty: Double, days: Int) -> Double? {
        guard let hashrate, days > 0 else { return nil }
        return SoloMiningMath.estimate(hashrateHPS: hashrate * 1e9, difficulty: difficulty,
                                       duration: Double(days) * 86_400)?.probabilityAtLeastOne
    }

    public func history(for miner: Miner?, window: String, metric: TrendMetric = .hashrate) -> PreviewHistory? {
        guard let range = FleetRecentRange(rawValue: window) else { return nil }
        let hashrates = miner?.series.points ?? fleetHashrates
        let points: [HashratePoint]
        switch metric {
        case .hashrate:
            points = hashrates
        case .temperature, .power:
            // DemoFleet has one current power and temperature observation, not
            // 24 hours of measurements. Never backfill them into the rate trace.
            let observation = miner.map { metric.reading($0.info) } ?? (metric == .power ? watts : nil)
            points = observation.map { [HashratePoint(date: capturedAt, value: $0)] } ?? []
        }
        return PreviewHistory(points: points, hashrates: hashrates, range: range, now: capturedAt)
    }
}
