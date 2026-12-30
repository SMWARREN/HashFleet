import SwiftUI
import Charts
import Accessibility
import HashFleetCore

/// VoiceOver Audio Graph descriptor provider for accessibility.
struct FleetAXChartDescriptorProvider: AXChartDescriptorRepresentable {
    let series: [MinerHistorySeries]
    let windowHeading: String
    let isDemo: Bool
    var trendSummary: String?

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        let current = makeChartDescriptor()
        descriptor.title = current.title
        descriptor.summary = current.summary
        descriptor.xAxis = current.xAxis
        descriptor.yAxis = current.yAxis
        descriptor.series = current.series
    }

    func makeChartDescriptor() -> AXChartDescriptor {
        let allPoints = series.flatMap(\.points).filter { $0.value.isFinite && $0.value >= 0 }
        let dates = allPoints.map(\.date)
        let values = allPoints.map(\.value)

        let minDate = dates.min() ?? Date()
        let maxDate = dates.max() ?? Date().addingTimeInterval(1)
        let maxGHs = values.max() ?? 0
        let displayUnit = FleetFormat.hashrateDisplayUnit(forGHs: maxGHs)
        let minY = 0.0
        let maxY = max(displayUnit.value(fromGHs: maxGHs), 1.0)

        let xAxis = AXNumericDataAxisDescriptor(
            title: "Time",
            range: minDate
                .timeIntervalSince1970...max(maxDate.timeIntervalSince1970, minDate.timeIntervalSince1970 + 1),
            gridlinePositions: []
        ) { val in
            Date(timeIntervalSince1970: val).formatted(date: .abbreviated, time: .standard)
        }

        let yAxis = AXNumericDataAxisDescriptor(
            title: "Hashrate in \(displayUnit.rawValue)",
            range: minY...maxY,
            gridlinePositions: []
        ) { val in
            "\(displayUnit.formatScaleValue(val)) \(displayUnit.rawValue)"
        }

        let seriesDescriptors = series.map { seriesDescriptor(for: $0, unit: displayUnit) }

        return AXChartDescriptor(
            title: isDemo ? "Simulated Hashrate History" : "Fleet Hashrate History",
            summary: chartSummary,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: seriesDescriptors
        )
    }

    private func seriesDescriptor(for history: MinerHistorySeries, unit: HashrateUnit) -> AXDataSeriesDescriptor {
        let points: [AXDataPoint] = history.points
            .filter { $0.value.isFinite && $0.value >= 0 }
            .sorted { $0.date < $1.date }
            .map { point in
                AXDataPoint(
                    x: point.date.timeIntervalSince1970,
                    y: unit.value(fromGHs: point.value),
                    label:
                        "\(history.name): \(FleetFormat.hashrateWithUnit(point.value)) at " +
                        point.date.formatted(date: .omitted, time: .standard)
                )
            }
        return AXDataSeriesDescriptor(
            name: history.name,
            isContinuous: true,
            dataPoints: points
        )
    }

    private var chartSummary: String {
        let scope = isDemo
            ? "Simulated hashrate history for \(series.count) miner(s) over \(windowHeading)."
            : "Recorded hashrate history for \(series.count) miner(s) over \(windowHeading)."
        return trendSummary.map { scope + " " + $0 } ?? scope
    }
}
