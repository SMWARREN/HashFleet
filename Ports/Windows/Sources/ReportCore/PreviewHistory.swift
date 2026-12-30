import Foundation
import HashFleetCore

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

    init(points: [HashratePoint], range: FleetRecentRange, now: Date) {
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
        let buckets = MinerUptimeHeatmapModel.buckets(readings: points.filter { $0.date <= end }, now: end)
        hours = buckets.map(\.average)
        activity = MinerUptimeHeatmapModel.summary(buckets)
    }
}

/// Kept separate from the demo, in memory only. Each successful simulator
/// read contributes at most one real sample, including an explicit zero.
public struct SimulatorHistory {
    private var points: [HashratePoint] = []

    public init() {}

    public mutating func record(_ info: MinerInfo, observedAt: Date) {
        guard let rate = FleetMetricTotal.reading(info, keys: FleetTotals.hashrateKeys),
              points.last.map({ $0.date < observedAt }) ?? true else { return }
        points.append(HashratePoint(date: observedAt, value: rate))
        points.removeAll { observedAt.timeIntervalSince($0.date) > 86_400 }
    }

    public func history(window: String, now: Date) -> PreviewHistory? {
        guard let range = FleetRecentRange(rawValue: window) else { return nil }
        return PreviewHistory(points: points, range: range, now: now)
    }
}
