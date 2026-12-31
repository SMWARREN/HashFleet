import Foundation
import HashFleetCore

/// XAML coordinates only. Windowing, gaps, downsampling and the focused scale
/// all come from the same history presentation declarations used on Mac.
public struct DashboardTrend {
    public struct Mark: Equatable, Sendable {
        public let x: Double
        public let y: Double
    }

    public let lines: [[Mark]]
    public let count: Int
    public let title: String
    public let start: Date
    public let end: Date
    public let minimum: String
    public let maximum: String
    public let unit: String
    public let summary: String

    init?(segments: [FleetHistorySegment], window: String, now: Date) {
        guard let range = FleetRecentRange(rawValue: window), now.timeIntervalSince1970.isFinite else { return nil }
        let since = now.addingTimeInterval(-range.interval)
        let scoped = segments.compactMap { segment -> FleetHistorySegment? in
            let points = FleetHistoryPresentation.boundedPoints(segment.points, since: since, until: now)
            return points.isEmpty ? nil : FleetHistorySegment(id: segment.id, points: points)
        }
        let values = scoped.flatMap { $0.points.map(\.value) }
        guard let domain = FleetHistoryPresentation.focusedYDomain(for: values),
              domain.upperBound.isFinite, domain.upperBound > domain.lowerBound,
              let low = values.min(), let high = values.max() else { return nil }
        title = range.rangeTitle
        count = values.count
        start = since
        end = now
        let display = FleetFormat.hashrateDisplayUnit(forGHs: high)
        unit = display.rawValue
        let decimals = display.value(fromGHs: high - low) < 0.1 ? 3 : 2
        minimum = FleetFormat.number(display.value(fromGHs: domain.lowerBound), decimals: decimals)
        maximum = FleetFormat.number(display.value(fromGHs: domain.upperBound), decimals: decimals)
        let sampleCount = count == 1 ? "1 sample" : "\(count) samples"
        summary = "\(title) · \(sampleCount) · Low \(FleetFormat.hashrateWithUnit(low)) · High \(FleetFormat.hashrateWithUnit(high))"
        let sampled = FleetHistoryPresentation.sampledSegments(scoped, maximumCount: FleetHistoryPresentation.dashboardChartPointBudget)
        lines = sampled.map { segment in
            segment.points.map { point in
                Mark(x: point.date.timeIntervalSince(since) / range.interval,
                     y: (domain.upperBound - point.value) / (domain.upperBound - domain.lowerBound))
            }
        }
    }
}

/// Adapt the Mac distribution calculation to a native segmented bar. Pass only
/// identifiers, display names and validated rates, never addresses or credentials.
public struct DashboardShare {
    public let name: String
    public let rate: String
    public let fraction: Double
    public let percent: String
    public let rgb: UInt32

    public static func slices(_ members: [(UUID, String, Double?)]) -> [Self] {
        var devices: [MinerDevice] = []
        var readings: [UUID: MinerSnapshot] = [:]
        var total = 0.0
        for (id, name, value) in members {
            guard let value, value.isFinite, value >= 0, readings[id] == nil else { return [] }
            total += value
            devices.append(MinerDevice(id: id, name: name, address: ""))
            readings[id] = MinerSnapshot(info: MinerInfo(raw: ["hashRate": .number(value)]))
        }
        guard total.isFinite, total > 0 else { return [] }
        return FleetHashrateShare.slices(devices: devices, snapshots: readings).map { slice in
            Self(name: slice.name, rate: slice.formattedHashrate, fraction: slice.fraction,
                 percent: slice.percentageString, rgb: slice.color.rgb)
        }
    }
}

// Native brush values for the pinned slice model's color index.
enum FleetChartPalette {
    static func color(for index: Int) -> Color {
        let palette = [SidebarTile.overview, .reports, .network, .about]
        let rgb = palette[index % palette.count].rgb
        return Color(red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}
