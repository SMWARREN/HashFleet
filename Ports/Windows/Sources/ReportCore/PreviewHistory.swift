import Foundation
import HashFleetCore

public enum TrendMetric: String, CaseIterable {
    case hashrate = "Hashrate"
    case power = "Power"
    case temperature = "Temperature"

    public func format(_ value: Double?) -> String {
        guard let value else { return "Not reported" }
        switch self {
        case .hashrate: return FleetFormat.hashrateWithUnit(value)
        case .power: return FleetFormat.measurement(value, unit: "W", decimals: 1)
        case .temperature: return FleetFormat.measurement(value, unit: "°C", decimals: 1)
        }
    }

    func reading(_ info: MinerInfo) -> Double? {
        switch self {
        case .hashrate: return FleetMetricTotal.reading(info, keys: FleetTotals.hashrateKeys)
        case .power: return FleetMetricTotal.reading(info, keys: FleetTotals.powerKeys)
        case .temperature:
            guard let value = FleetFormat.sensor(info, keys: "temp"), value > 0, value <= 200 else { return nil }
            return value
        }
    }
}

public struct PreviewHistory {
    public static var windows: [String] { FleetRecentRange.allCases.map(\.rawValue) }
    public let title: String
    public let count: Int
    public let minimum: Double?
    public let maximum: Double?
    public let mean: Double?
    public let columns: [Double?]
    public let hours: [Double?]
    public let activity: String

    init(points: [HashratePoint], hashrates: [HashratePoint], range: FleetRecentRange, now: Date) {
        let end = now
        let start = end.addingTimeInterval(-range.interval)
        let readings = FleetHistoryPresentation.boundedPoints(points, since: start, until: end)
        title = range.rangeTitle
        count = readings.count
        minimum = readings.map(\.value).min()
        maximum = readings.map(\.value).max()
        mean = readings.isEmpty ? nil : readings.reduce(0) { $0 + $1.value } / Double(readings.count)
        // Native chart uses fixed time bins. A missing interval must stay a gap,
        // not a zero reading or an interpolation from a previous session.
        let width = 48
        var bins = Array(repeating: [Double](), count: width)
        for point in readings {
            let elapsed = point.date.timeIntervalSince(start)
            let index = min(width - 1, max(0, Int(elapsed / range.interval * Double(width))))
            bins[index].append(point.value)
        }
        columns = bins.map { $0.isEmpty ? nil : $0.reduce(0, +) / Double($0.count) }
        let buckets = MinerUptimeHeatmapModel.buckets(readings: hashrates.filter { $0.date <= end }, now: end)
        hours = buckets.map(\.average)
        activity = MinerUptimeHeatmapModel.summary(buckets)
    }
}

/// Kept separate from the demo, in memory only. Each successful simulator
/// read contributes at most one real sample, including an explicit zero.
public struct SimulatorHistory {
    private var series: [TrendMetric: [HashratePoint]] = [:]
    var powerPoints: [HashratePoint] { series[.power] ?? [] }
    private var lastObservation: Date?

    public init() {}

    public func detail(info: MinerInfo, observed: Date) -> DetailPresentation {
        DetailPresentation(info: info, observed: observed, history: series[.hashrate] ?? [])
    }

    public mutating func record(_ info: MinerInfo, observedAt: Date) {
        guard observedAt.timeIntervalSince1970.isFinite,
              lastObservation.map({ $0 < observedAt }) ?? true else { return }
        var recorded = false
        for metric in TrendMetric.allCases {
            series[metric]?.removeAll { observedAt.timeIntervalSince($0.date) > 86_400 }
            if let value = metric.reading(info) {
                series[metric, default: []].append(HashratePoint(date: observedAt, value: value))
                recorded = true
            }
        }
        if recorded { lastObservation = observedAt }
    }

    private static func segments(_ members: [(UUID, SimulatorHistory)], now: Date, metric: TrendMetric) -> [FleetHistorySegment] {
        let histories = members.map { id, history in
            let samples = (history.series[metric] ?? []).filter { $0.date <= now }
            return MinerHistorySeries(id: id, name: "", points: samples)
        }
        return FleetHistoryAggregation.segments(histories: histories, expectedIDs: histories.map(\.id))
    }

    public static func trend(_ members: [(UUID, SimulatorHistory)], window: String, now: Date) -> DashboardTrend? {
        DashboardTrend(segments: segments(members, now: now, metric: .hashrate), window: window, now: now)
    }

    // Use roster order (not search results) as the reference, preserving empty members.
    public static func fleet(_ members: [(UUID, SimulatorHistory)], window: String, now: Date,
                             metric: TrendMetric = .hashrate) -> PreviewHistory? {
        guard metric != .temperature, let range = FleetRecentRange(rawValue: window) else { return nil }
        func totals(_ kind: TrendMetric) -> [HashratePoint] {
            segments(members, now: now, metric: kind).flatMap(\.points)
        }
        let rates = totals(.hashrate)
        return PreviewHistory(points: metric == .hashrate ? rates : totals(metric), hashrates: rates, range: range, now: now)
    }

    public func history(window: String, now: Date, metric: TrendMetric = .hashrate) -> PreviewHistory? {
        guard let range = FleetRecentRange(rawValue: window) else { return nil }
        return PreviewHistory(points: series[metric] ?? [], hashrates: series[.hashrate] ?? [], range: range, now: now)
    }
}
