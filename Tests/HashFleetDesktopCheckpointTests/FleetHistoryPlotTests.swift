import Foundation
import HashFleetCore
import Testing
#if SWIFT_PACKAGE
@testable import HashFleetDesktopCompatibility
#else
@testable import HashFleetMac
#endif

@Suite("Production history plot input")
struct FleetHistoryPlotTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func emptyPlotRetainsTheSafeDefaultDomain() {
        let plot = FleetHistoryPlot(histories: [], window: .daily, recentRange: .hour,
                                    isMinerDetail: false, usesLargeAxisLabels: false)
        #expect(plot.series.isEmpty)
        #expect(plot.lastDate == nil)
        #expect(plot.edgeDates.isEmpty)
        #expect(plot.yDomain == 0...1)
        #expect(plot.displayUnit == .gigaHashesPerSecond)
    }

    @Test func unsampledHistoryDeterminesUnitsAndExplicitGapsSurvive() throws {
        let first = HashratePoint(date: start, value: 100)
        let last = HashratePoint(date: start.addingTimeInterval(60), value: 200)
        let unsampledHigh = HashratePoint(date: start.addingTimeInterval(30), value: 2_000)
        let series = MinerHistorySeries(name: "Fixture", points: [first, unsampledHigh, last])
        let segments = [FleetHistorySegment(id: 7, points: [first]), FleetHistorySegment(id: 11, points: [last])]
        let plot = FleetHistoryPlot(histories: [series], segments: segments, window: .daily, recentRange: .hour,
                                    isMinerDetail: false, usesLargeAxisLabels: false)

        #expect(plot.displayUnit == .teraHashesPerSecond)
        #expect(plot.scaleIdentity.segments == [[true, true]])
        let plotted = try #require(plot.series.first)
        #expect(plotted.segments.map(\.id) == [7, 11])
        #expect(plotted.history.points == [first, last])
        #expect(plot.yDomain == FleetHistoryPresentation.focusedYDomain(for: [0.1, 0.2]))
        #expect(plot.accessibilityTrend == "First reading: \(FleetFormat.hashrateWithUnit(100)). Latest reading: \(FleetFormat.hashrateWithUnit(200)).")
    }

    @Test func largerAxisLabelsUseLatestDateWhileKeepingTheSameRenderedData() {
        let first = HashratePoint(date: start, value: 2_100)
        let last = HashratePoint(date: start.addingTimeInterval(120), value: 2_200)
        let history = MinerHistorySeries(name: "Fixture", points: [first, last])
        let normal = FleetHistoryPlot(histories: [history], window: .daily, recentRange: .hour,
                                      isMinerDetail: false, usesLargeAxisLabels: false)
        let large = FleetHistoryPlot(histories: [history], window: .daily, recentRange: .hour,
                                     isMinerDetail: false, usesLargeAxisLabels: true)

        #expect(normal.edgeDates == [first.date, last.date])
        #expect(large.edgeDates == [last.date])
        #expect(normal.scaleIdentity == large.scaleIdentity)
        #expect(normal.yDomain == large.yDomain)
        #expect(normal.plottedHistories == large.plottedHistories)
    }

    @Test func detailRetainsMoreSamplesWithoutChangingTheSource() throws {
        let points = (0..<241).map { index in
            HashratePoint(date: start.addingTimeInterval(Double(index * 5)), value: Double(2_000 + index))
        }
        let history = MinerHistorySeries(name: "Fixture", points: points)
        let dashboard = FleetHistoryPlot(histories: [history], window: .daily, recentRange: .hour,
                                         isMinerDetail: false, usesLargeAxisLabels: false)
        let detail = FleetHistoryPlot(histories: [history], window: .daily, recentRange: .hour,
                                      isMinerDetail: true, usesLargeAxisLabels: false)
        let overviewHistory = try #require(dashboard.plottedHistories.first)
        let detailHistory = try #require(detail.plottedHistories.first)

        #expect(overviewHistory.points.count <= 48)
        #expect(detailHistory.points.count <= 180)
        #expect(detailHistory.points.count > overviewHistory.points.count)
        #expect(overviewHistory.points.first == detailHistory.points.first)
        #expect(overviewHistory.points.last == detailHistory.points.last)
        #expect(history.points == points)
    }
}
