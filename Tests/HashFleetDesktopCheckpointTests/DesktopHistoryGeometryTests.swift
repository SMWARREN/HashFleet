import Foundation
import HashFleetCore
import Testing
#if SWIFT_PACKAGE
@testable import HashFleetDesktopCompatibility

/// Fixture coverage for the pure history projection used by the native `DesktopFleetHistoryPlot`.
/// These assert the render-agnostic geometry only: GH/s conversion to the plot's display unit, the
/// plotted domain, segment gaps, singleton dots, dash parity, and a stable date/range projection.
/// They never draw, query history, or mount a view.
@Suite("Desktop history geometry projection")
struct DesktopHistoryGeometryTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func plot(
        _ histories: [MinerHistorySeries],
        segments: [FleetHistorySegment]? = nil,
        window: HistoryWindow = .daily,
        isMinerDetail: Bool = false,
        usesLargeAxisLabels: Bool = false
    ) -> FleetHistoryPlot {
        FleetHistoryPlot(histories: histories, segments: segments, window: window,
                         recentRange: .hour, isMinerDetail: isMinerDetail,
                         usesLargeAxisLabels: usesLargeAxisLabels)
    }

    // MARK: - Empty

    @Test func emptyPlotProducesNoDomainAndNoSeries() {
        let projection = DesktopHistoryGeometry.project(plot([]))
        #expect(projection.domain == nil)
        #expect(projection.isEmpty)
        #expect(projection.series.isEmpty)
        #expect(projection.edgeTicks.isEmpty)
        #expect(projection.displayUnit == .gigaHashesPerSecond)
    }

    // MARK: - GH/s conversion and domain

    @Test func convertsStoredGHsToTheDisplayUnitAndKeepsTheFocusedDomain() throws {
        // A fleet max of 2_000 GH/s picks TH/s, matching FleetHistoryPlot.displayUnit.
        let points = [
            HashratePoint(date: start, value: 1_000),
            HashratePoint(date: start.addingTimeInterval(60), value: 2_000)
        ]
        let history = MinerHistorySeries(name: "Fixture", points: points)
        let source = plot([history])
        let projection = DesktopHistoryGeometry.project(source)

        #expect(projection.displayUnit == .teraHashesPerSecond)
        let domain = try #require(projection.domain)
        #expect(domain.xStart == start)
        #expect(domain.xEnd == start.addingTimeInterval(60))
        // Domain comes straight from the production plot, already in display units.
        #expect(domain.yLower == source.yDomain.lowerBound)
        #expect(domain.yUpper == source.yDomain.upperBound)

        let projectedValues = projection.series.first?.segments.first?.points.map(\.value)
        #expect(projectedValues == [1.0, 2.0]) // 1000 GH/s = 1 TH/s, 2000 GH/s = 2 TH/s.

        // Endpoints normalize to the plot edges; values map into the focused domain.
        let first = try #require(projection.series.first?.segments.first?.points.first)
        let last = try #require(projection.series.first?.segments.first?.points.last)
        #expect(first.x == 0)
        #expect(last.x == 1)
        #expect(abs(first.y - (1.0 - domain.yLower) / (domain.yUpper - domain.yLower)) < 1e-12)
        #expect(abs(last.y - (2.0 - domain.yLower) / (domain.yUpper - domain.yLower)) < 1e-12)
    }

    // MARK: - Segment gaps

    @Test func explicitRecordingGapsStayAsSeparateSegments() throws {
        let first = HashratePoint(date: start, value: 100)
        let last = HashratePoint(date: start.addingTimeInterval(600), value: 200)
        let history = MinerHistorySeries(name: "Fixture", points: [first, last])
        // A >5-minute gap splits the recording into two segments.
        let segments = [
            FleetHistorySegment(id: 3, points: [first]),
            FleetHistorySegment(id: 9, points: [last])
        ]
        let projection = DesktopHistoryGeometry.project(plot([history], segments: segments))

        let series = try #require(projection.series.first)
        #expect(series.segments.map(\.id) == [3, 9])
        // Each isolated reading is a dot, never a bridged line across the gap.
        #expect(series.segments.allSatisfy { $0.isDot })
        #expect(series.segments.flatMap(\.points).map(\.date) == [first.date, last.date])
    }

    @Test func aContinuousSegmentKeepsItsPointsInOrderForTheLine() throws {
        let points = (0..<4).map { HashratePoint(date: start.addingTimeInterval(Double($0 * 60)), value: Double(100 + $0)) }
        let history = MinerHistorySeries(name: "Fixture", points: points)
        let projection = DesktopHistoryGeometry.project(plot([history]))

        let segment = try #require(projection.series.first?.segments.first)
        #expect(!segment.isDot)
        #expect(segment.points.map(\.date) == points.map(\.date))
        // x strictly increases across the continuous run.
        let xs = segment.points.map(\.x)
        #expect(zip(xs, xs.dropFirst()).allSatisfy { $0 < $1 })
    }

    // MARK: - Singleton

    @Test func singletonPlotCentersTheLoneDotWithoutInventingASpan() throws {
        let only = HashratePoint(date: start, value: 500)
        let history = MinerHistorySeries(name: "Fixture", points: [only])
        let source = plot([history])
        let projection = DesktopHistoryGeometry.project(source)

        let domain = try #require(projection.domain)
        #expect(!domain.hasTimeSpan) // one timestamp, no span invented
        let point = try #require(projection.series.first?.segments.first?.points.first)
        #expect(projection.series.first?.segments.first?.isDot == true)
        #expect(point.x == 0.5) // centered, matching Charts' lone-sample behavior
        // A single reading uses the latest-date edge tick, anchored trailing.
        #expect(projection.edgeTicks.count == 1)
        #expect(projection.edgeTicks.first?.anchorTrailing == true)
        #expect(projection.edgeTicks.first?.date == source.lastDate)
    }

    // MARK: - Stable date/range projection

    @Test func edgeTicksMirrorThePlotEdgeDatesAndLabels() throws {
        let first = HashratePoint(date: start, value: 100)
        let last = HashratePoint(date: start.addingTimeInterval(7200), value: 140)
        let history = MinerHistorySeries(name: "Fixture", points: [first, last])
        let source = plot([history])
        let projection = DesktopHistoryGeometry.project(source)

        #expect(projection.edgeTicks.map(\.date) == source.edgeDates)
        #expect(projection.edgeTicks.map(\.label) == source.edgeDates.map { $0.formatted(source.axisFormat) })
        // Two ticks: leading anchors to the first date, trailing to the latest.
        #expect(projection.edgeTicks.count == 2)
        #expect(projection.edgeTicks.first?.anchorTrailing == false)
        #expect(projection.edgeTicks.last?.anchorTrailing == true)
        #expect(projection.edgeTicks.first?.x == 0)
        #expect(projection.edgeTicks.last?.x == 1)
    }

    @Test func largeAxisLabelsCollapseToTheLatestTickWithoutChangingTheData() throws {
        let first = HashratePoint(date: start, value: 2_100)
        let last = HashratePoint(date: start.addingTimeInterval(120), value: 2_200)
        let history = MinerHistorySeries(name: "Fixture", points: [first, last])
        let normal = DesktopHistoryGeometry.project(plot([history], usesLargeAxisLabels: false))
        let large = DesktopHistoryGeometry.project(plot([history], usesLargeAxisLabels: true))

        #expect(normal.edgeTicks.count == 2)
        #expect(large.edgeTicks.count == 1)
        #expect(large.edgeTicks.first?.anchorTrailing == true)
        // The plotted data is identical regardless of label size.
        #expect(normal.series == large.series)
        #expect(normal.domain == large.domain)
    }

    @Test func projectionIsDeterministicForTheSameInput() {
        let points = (0..<6).map { HashratePoint(date: start.addingTimeInterval(Double($0 * 90)), value: Double(300 + $0 * 7)) }
        let history = MinerHistorySeries(name: "Fixture", points: points)
        let source = plot([history])
        #expect(DesktopHistoryGeometry.project(source) == DesktopHistoryGeometry.project(source))
    }

    // MARK: - Multi-series palette and dash parity

    @Test func comparisonDashCyclesTheSamePatternTableAsTheProductionPalette() {
        let expected: [[CGFloat]] = [[], [7, 4], [2, 4], [9, 3, 2, 3], [13, 4], [4, 2, 1, 2]]
        for index in 0..<12 {
            #expect(FleetChartPalette.comparisonDash(for: index) == expected[index % expected.count])
        }
        #expect(FleetChartMarkStyle.selectionDash == [4, 4])
    }

    @Test func seriesKeepTheirPaletteIndexAcrossMultipleMiners() throws {
        let a = MinerHistorySeries(name: "A", points: [
            HashratePoint(date: start, value: 100), HashratePoint(date: start.addingTimeInterval(60), value: 110)
        ])
        let b = MinerHistorySeries(name: "B", points: [
            HashratePoint(date: start, value: 200), HashratePoint(date: start.addingTimeInterval(60), value: 210)
        ])
        let projection = DesktopHistoryGeometry.project(plot([a, b]))
        #expect(projection.series.map(\.seriesIndex) == [0, 1])
        // Every segment carries its owning series index.
        #expect(projection.series[0].segments.allSatisfy { $0.seriesIndex == 0 })
        #expect(projection.series[1].segments.allSatisfy { $0.seriesIndex == 1 })
        #expect(FleetChartPalette.colors == [FleetTheme.accent, FleetTheme.positive, FleetTheme.chartThird, FleetTheme.chartFourth])
        #expect(FleetChartPalette.color(for: 4) == FleetChartPalette.color(for: 0))
    }

    // MARK: - Dash run splitting

    @Test func dashedRunsSplitAHorizontalLineIntoOnRuns() {
        // Pattern [4, 4] over a 16-unit line → on runs at [0,4] and [8,12].
        let line = [SIMD2<Double>(0, 0), SIMD2<Double>(16, 0)]
        let runs = DesktopHistoryGeometry.dashedRuns(line, pattern: [4, 4])
        #expect(runs.count == 2)
        #expect(runs[0].first?.x == 0 && runs[0].last?.x == 4)
        #expect(runs[1].first?.x == 8 && runs[1].last?.x == 12)
    }

    @Test func dashedRunsReturnTheWholeLineForAnEmptyOrSolidPattern() {
        let line = [SIMD2<Double>(0, 0), SIMD2<Double>(10, 0)]
        #expect(DesktopHistoryGeometry.dashedRuns(line, pattern: []) == [line])
        // A pattern containing a non-positive value is treated as solid, never dropped silently.
        #expect(DesktopHistoryGeometry.dashedRuns(line, pattern: [5, 0]) == [line])
    }

    @Test func dashedRunsNeedAtLeastTwoPoints() {
        #expect(DesktopHistoryGeometry.dashedRuns([], pattern: [4, 4]).isEmpty)
        #expect(DesktopHistoryGeometry.dashedRuns([SIMD2<Double>(1, 1)], pattern: [4, 4]).isEmpty)
    }

    @Test func dashTransitionsAtVerticesDoNotDuplicatePoints() {
        let corners: [SIMD2<Double>] = [.init(0, 0), .init(4, 0), .init(4, 4), .init(8, 4)]
        #expect(DesktopHistoryGeometry.dashedRuns(corners, pattern: [4, 4]) == [
            Array(corners[0...1]), Array(corners[2...3])
        ])
    }

    // MARK: - Coordinate mapping edge cases

    @Test func normalizedMappingClampsAndCentersDegenerateDomains() {
        let flat = DesktopHistoryGeometry.Domain(xStart: start, xEnd: start, yLower: 5, yUpper: 5)
        #expect(DesktopHistoryGeometry.normalizedX(start, in: flat) == 0.5)
        #expect(DesktopHistoryGeometry.normalizedY(5, in: flat) == 0.5)

        let spanned = DesktopHistoryGeometry.Domain(
            xStart: start, xEnd: start.addingTimeInterval(100), yLower: 0, yUpper: 10
        )
        // Out-of-range x clamps; y is not clamped so a baseline below the floor can be requested.
        #expect(DesktopHistoryGeometry.normalizedX(start.addingTimeInterval(-50), in: spanned) == 0)
        #expect(DesktopHistoryGeometry.normalizedX(start.addingTimeInterval(200), in: spanned) == 1)
        #expect(DesktopHistoryGeometry.normalizedY(5, in: spanned) == 0.5)
        #expect(DesktopHistoryGeometry.normalizedY(-5, in: spanned) == -0.5)
    }

    @Test func pointerUsesTheSameHorizontalScaleAsTheMarks() {
        let end = start.addingTimeInterval(120)
        let domain = DesktopHistoryGeometry.Domain(xStart: start, xEnd: end, yLower: 2.92, yUpper: 3.11)
        let scale = DesktopHistoryGeometry.HorizontalScale(width: 120)
        #expect(scale.position(for: 0) == 16)
        #expect(scale.position(for: 1) == 96)
        #expect(scale.date(at: 56, domain: domain) == start.addingTimeInterval(60))
        #expect(scale.date(at: -1, domain: domain) == start)
        #expect(scale.date(at: 120, domain: domain) == end)
        #expect(scale.date(at: .nan, domain: domain) == nil)
        #expect(DesktopHistoryGeometry.HorizontalScale(width: 0).date(at: 0, domain: domain) == nil)
        let ticks = DesktopHistoryGeometry.valueTicks(in: domain)
        #expect(ticks.allSatisfy { (domain.yLower...domain.yUpper).contains($0) })
        #expect(ticks.map { Int(($0 * 100).rounded()) } == [295, 300, 305, 310])
    }

    @Test func keyboardStepsThroughRealDatesAndStopsAtEitherEnd() {
        let middle = start.addingTimeInterval(10)
        let last = start.addingTimeInterval(900)
        let dates = [start, middle, last]
        #expect(DesktopHistoryGeometry.step(.first, from: last, across: dates) == start)
        #expect(DesktopHistoryGeometry.step(.last, from: start, across: dates) == last)
        #expect(DesktopHistoryGeometry.step(.next, from: middle, across: dates) == last)
        #expect(DesktopHistoryGeometry.step(.previous, from: last, across: dates) == middle)
        #expect(DesktopHistoryGeometry.step(.previous, from: start, across: dates) == start)
        #expect(DesktopHistoryGeometry.step(.next, from: last, across: dates) == last)
        #expect(DesktopHistoryGeometry.step(.next, from: nil, across: []) == nil)
    }
}
#endif
