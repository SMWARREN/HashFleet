import Foundation
import HashFleetCore

/// Each slot represents one roster member. Missing and stale readings still count
/// against coverage, even if a sidebar filter has hidden the miner.
public struct FleetEstimate {
    public let hashrate: Double?
    public let watts: Double?
    public let efficiency: Double?
    public var dailyEnergy: Double? { watts.map { $0 * 0.024 } }

    public init(_ readings: [MinerInfo?]) {
        let totals = FleetTotals(snapshots: readings.map { MinerSnapshot(info: $0) })
        func complete(_ total: FleetMetricTotal) -> Double? {
            total.hasReading && total.isComplete && total.value.isFinite ? total.value : nil
        }
        hashrate = complete(totals.hashrate)
        watts = complete(totals.power)
        efficiency = totals.efficiency.value
    }

    public func cost(rate: Double, days: Int) -> Double? {
        guard let dailyEnergy, (0...100_000).contains(rate), days > 0 else { return nil }
        let result = dailyEnergy * rate * Double(days)
        return result.isFinite ? result : nil
    }

    public func probability(difficulty: Double, days: Int) -> Double? {
        guard let hashrate, days > 0 else { return nil }
        return SoloMiningMath.estimate(hashrateHPS: hashrate * 1e9, difficulty: difficulty,
                                       duration: Double(days) * 86_400)?.probabilityAtLeastOne
    }
}
