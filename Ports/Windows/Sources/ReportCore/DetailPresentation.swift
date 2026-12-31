import Foundation
import HashFleetCore

/// Read-only miner detail facts for the Windows cards. Missing fields stay missing.
/// An explicit zero is kept. Pool hosts are sanitized and credentials are never copied.
public struct DetailPresentation: Equatable, Sendable {
    public struct Reading: Equatable, Sendable, Identifiable {
        public let id: String
        public let title: String
        public let value: String
        public let number: String
        public let unit: String
    }

    public typealias Mark = DashboardTrend.Mark

    public struct Trend: Equatable, Sendable {
        public let title: String
        public let summary: String
        public let comparison: String?
        public let lines: [[Mark]]
        public let low: String
        public let high: String
        public let count: Int
    }

    public struct ActivityHour: Equatable, Sendable {
        public let average: Double?
        public let label: String
    }

    public struct ShareRow: Equatable, Sendable, Identifiable {
        public let id: String
        public let title: String
        public let value: String
    }

    public struct PoolStatus: Equatable, Sendable {
        public let title: String
        public let host: String
        public let usingFallback: Bool?
        public let response: String
        public let difficulty: String
        public let best: String
        public let session: String
    }

    public let conditions: [Reading]
    public let trend: Trend?
    public let activity: String
    public let hours: [ActivityHour]
    public let shares: [ShareRow]
    public let pool: PoolStatus

    init(info: MinerInfo, observed: Date?, history: [HashratePoint] = []) {
        let diagnostics = MinerDiagnosticsModel(info: info)
        conditions = Self.conditions(diagnostics)
        trend = Self.trend(diagnostics, observed: observed, history: history)
        let buckets = MinerUptimeHeatmapModel.buckets(readings: history, now: observed ?? Date())
        activity = history.isEmpty ? "No recorded mining activity." : MinerUptimeHeatmapModel.summary(buckets)
        hours = history.isEmpty ? [] : buckets.map {
            ActivityHour(average: $0.average, label: Self.activityLabel($0.average))
        }
        shares = MinerShareSummary(info: info).reportedMetrics.map {
            ShareRow(id: $0.id, title: $0.title, value: $0.value)
        }
        pool = Self.pool(diagnostics.pool)
    }

    private static func conditions(_ model: MinerDiagnosticsModel) -> [Reading] {
        let thermal = model.thermal
        let electrical = model.electrical
        return [
            reading("temp", "Temperature", thermal.primaryChipTempCelsius, "°C", decimals: 1),
            reading("temp2", "Temperature 2", thermal.isSecondaryTempAvailable ? thermal.secondaryChipTempCelsius : nil, "°C", decimals: 1),
            reading("vr", "VR temperature", thermal.isVRTempAvailable ? thermal.vrTempCelsius : nil, "°C", decimals: 1),
            reading("power", "Power", electrical.powerWatts, "W", decimals: 1),
            reading("fan", "Fan speed", thermal.fanSpeedPercent, "%", decimals: 0),
            reading("fan1", "Fan", thermal.fan1RPM, "RPM", decimals: 0),
            reading("fan2", "Fan 2", thermal.isFan2Available ? thermal.fan2RPM : nil, "RPM", decimals: 0),
            reading("efficiency", "Efficiency", electrical.efficiencyJoulesPerTerahash, "J/TH", decimals: 1)
        ].compactMap { $0 }
    }

    private static func reading(_ id: String, _ title: String, _ value: Double?, _ unit: String, decimals: Int) -> Reading? {
        guard let value, value.isFinite, value >= 0 else { return nil }
        let number = FleetFormat.number(value, decimals: decimals)
        let shown = value == 0 && unit == "RPM" ? "0 RPM (or stopped)" : "\(number) \(unit)"
        return Reading(id: id, title: title, value: shown, number: number, unit: unit)
    }

    private static func trend(_ model: MinerDiagnosticsModel, observed: Date?, history: [HashratePoint]) -> Trend? {
        let comparison = model.hashrateTrend?.title
        guard let observed, observed.timeIntervalSince1970.isFinite else {
            return comparison.map { Trend(title: "Hashrate trend", summary: $0, comparison: $0, lines: [], low: "", high: "", count: 0) }
        }
        let window = FleetRecentRange.fifteenMinutes
        let since = observed.addingTimeInterval(-window.interval)
        let points = FleetHistoryPresentation.boundedPoints(history, since: since, until: observed)
        guard let domain = FleetHistoryPresentation.focusedYDomain(for: points.map(\.value)),
              domain.upperBound.isFinite, domain.upperBound > domain.lowerBound,
              let low = points.map(\.value).min(), let high = points.map(\.value).max() else {
            return comparison.map { Trend(title: window.rangeTitle, summary: $0, comparison: $0, lines: [], low: "", high: "", count: 0) }
        }
        let sampled = FleetHistoryPresentation.sampledSegments(
            FleetHistoryPresentation.segments(points),
            maximumCount: FleetHistoryPresentation.detailChartPointBudget
        )
        let span = domain.upperBound - domain.lowerBound
        let lines = sampled.map { segment in
            segment.points.map { point in
                Mark(x: point.date.timeIntervalSince(since) / window.interval,
                     y: (domain.upperBound - point.value) / span)
            }
        }
        let count = points.count
        let samples = count == 1 ? "1 sample" : "\(count) samples"
        return Trend(
            title: window.rangeTitle,
            summary: "\(window.rangeTitle) · \(samples) · Low \(FleetFormat.hashrateWithUnit(low)) · High \(FleetFormat.hashrateWithUnit(high))",
            comparison: comparison,
            lines: lines,
            low: FleetFormat.hashrateWithUnit(low),
            high: FleetFormat.hashrateWithUnit(high),
            count: count
        )
    }

    private static func activityLabel(_ average: Double?) -> String {
        guard let average else { return "missing" }
        return average == 0 ? "zero" : FleetFormat.hashrateWithUnit(average)
    }

    private static func pool(_ pool: MinerDiagnosticsModel.PoolAndConnection) -> PoolStatus {
        let host = MinerDiagnosticsModel.sanitizeStratumURL(pool.activeConnectionURL) ?? "Not reported"
        return PoolStatus(
            title: pool.activeConnectionTitle,
            host: host,
            usingFallback: pool.isUsingFallback,
            response: pool.responseTimeMs.map { FleetFormat.measurement($0, unit: "ms", decimals: 1) } ?? "Not reported",
            difficulty: pool.poolDifficulty.map { FleetFormat.number($0, decimals: 0) } ?? "Not reported",
            best: pool.bestDiff ?? "Not reported",
            session: pool.bestSessionDiff ?? "Not reported"
        )
    }
}
