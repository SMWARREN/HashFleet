import Foundation
import Testing
import HashFleetCore
#if SWIFT_PACKAGE
@testable import HashFleetDesktopCompatibility
#elseif os(macOS)
@testable import HashFleetMac
#else
@testable import HashFleet
#endif

@Suite("Bounded chart rendering", .serialized)
struct FleetHistoryChartBudgetTests {
    private let base = Date(timeIntervalSince1970: 1_790_000_000)

    private func samePoint(_ lhs: HashratePoint?, _ rhs: HashratePoint?) -> Bool {
        lhs?.date == rhs?.date && lhs?.value == rhs?.value
    }

    private func samePoints(_ lhs: [HashratePoint], _ rhs: [HashratePoint]) -> Bool {
        lhs.count == rhs.count && zip(lhs, rhs).allSatisfy { samePoint($0, $1) }
    }

    private func contains(_ points: [HashratePoint], _ point: HashratePoint) -> Bool {
        points.contains { samePoint($0, point) }
    }

    private func fragmentedHistory() -> (MinerHistorySeries, [FleetHistorySegment]) {
        let segments = (0..<128).map { segment in
            FleetHistorySegment(id: segment, points: (0..<96).map { index in
                HashratePoint(
                    date: base.addingTimeInterval(Double(segment * 1_200 + index * 5)),
                    value: 2_500 + sin(Double(segment * 96 + index) / 7) * 120
                )
            })
        }
        return (MinerHistorySeries(name: "Offline fixture", points: segments.flatMap(\.points)), segments)
    }

    @Test(arguments: [-2, 0, 1, 2, 3, 4, 5, 48, 180, 20_000])
    func samplingAlwaysHonorsTheRequestedBudget(budget: Int) {
        let (history, segments) = fragmentedHistory()
        let rendered = FleetHistoryChartSeries(history: history, segments: segments, maximumCount: budget)
        let limit = max(0, budget)
        #expect(rendered.history.points.count <= limit)
        #expect(samePoints(rendered.history.points, rendered.segments.flatMap(\.points)))
        #expect(rendered.id == history.id)
        #expect(rendered.history.name == history.name)
        #expect(history.points.count == 12_288, "Rendering must not mutate full-resolution history")
        if budget == 1 {
            #expect(samePoints(rendered.history.points, [history.points.last!]))
        } else if budget >= 2 {
            #expect(samePoint(rendered.history.points.first, history.points.first))
            #expect(samePoint(rendered.history.points.last, history.points.last))
        } else {
            #expect(rendered.segments.isEmpty)
        }
        for segment in rendered.segments {
            let original = segments.first { $0.id == segment.id }!
            #expect(segment.points.allSatisfy { contains(original.points, $0) },
                    "A rendered line must never bridge different recorded segments")
        }
    }

    @Test func fragmentedFleetUsesOneBudgetRatherThanOnePerSegment() {
        let (history, segments) = fragmentedHistory()
        for budget in [FleetHistoryPresentation.dashboardChartPointBudget,
                       FleetHistoryPresentation.detailChartPointBudget] {
            let legacyCount = segments.reduce(0) {
                $0 + FleetHistoryPresentation.sampledPoints($1.points, maximumCount: budget).count
            }
            #expect(legacyCount > budget, "Positive control must exercise the former budget overflow")
            let rendered = FleetHistoryChartSeries(history: history, segments: segments, maximumCount: budget)
            #expect(rendered.history.points.count <= budget)
            #expect(Set(rendered.segments.map(\.id)).count == rendered.segments.count)
        }
    }

    @Test func continuousDayDoesNotAcquireGapsFromDownsampling() throws {
        let points = (0...1_440).map {
            HashratePoint(date: base.addingTimeInterval(Double($0) * 60), value: Double(2_000 + $0 % 20))
        }
        let rendered = FleetHistoryChartSeries(
            history: MinerHistorySeries(name: "Continuous recording", points: points), maximumCount: 48
        )
        #expect(rendered.segments.count == 1)
        let segment = try #require(rendered.segments.first)
        #expect(segment.points.count <= 48)
        #expect(samePoint(segment.points.first, points.first))
        #expect(samePoint(segment.points.last, points.last))
        #expect(zip(segment.points, segment.points.dropFirst()).contains {
            $1.date.timeIntervalSince($0.date) > FleetHistoryPresentation.maximumConnectedGap
        }, "The fixture must expose the false gaps created by segmenting after downsampling")
    }

    @Test func explicitAlignmentInterruptionsSurviveEvenWhenTheirDatesAreClose() {
        let points = (0..<4).map {
            HashratePoint(date: base.addingTimeInterval(Double($0) * 10), value: Double($0))
        }
        let history = MinerHistorySeries(name: "Interrupted alignment", points: points)
        let segments = [FleetHistorySegment(id: 11, points: Array(points.prefix(2))),
                        FleetHistorySegment(id: 29, points: Array(points.suffix(2)))]
        let rendered = FleetHistoryChartSeries(history: history, segments: segments, maximumCount: 48)
        #expect(rendered.segments.map(\.id) == [11, 29])
        #expect(zip(rendered.segments, segments).allSatisfy { samePoints($0.points, $1.points) })
        #expect(FleetHistoryChartSeries(history: history, segments: [], maximumCount: 48).segments.isEmpty)
    }

    @Test func rollingPayloadKeepsSeriesIdentityAndFullResolutionInspection() throws {
        let id = UUID()
        for revision in 0..<100 {
            let points = (0..<240).map {
                HashratePoint(date: base.addingTimeInterval(Double(revision + $0) * 10),
                              value: 2_500 + sin(Double(revision + $0) / 7) * 120)
            }
            let source = MinerHistorySeries(id: id, name: "Rolling fixture", points: points)
            let rendered = FleetHistoryChartSeries(history: source, maximumCount: 48)
            #expect(rendered.id == id)
            #expect(rendered.segments.map(\.id) == [0])
            #expect(rendered.history.points.count <= 48)
            let omitted = try #require(points.first { !contains(rendered.history.points, $0) })
            let selection = try #require(FleetChartSelection.resolve(
                at: omitted.date, in: [source], tolerance: 0, clusterTolerance: 0
            ))
            #expect(selection.selectedDate == omitted.date)
            #expect(selection.seriesValues.first?.value == omitted.value)
            #expect(samePoints(source.points, points))
        }
    }

    @Test(arguments: [-1, 0, 1, 2, 3, 4, 5, 6, 7, 48])
    func emptyAndShortInputsRemainBounded(budget: Int) {
        for count in 0...9 {
            let points = (0..<count).map {
                HashratePoint(date: base.addingTimeInterval(Double($0)), value: Double($0))
            }
            let sampled = FleetHistoryPresentation.sampledPoints(points, maximumCount: budget)
            #expect(sampled.count <= min(count, max(0, budget)))
            #expect(sampled.allSatisfy { contains(points, $0) })
            if budget >= count { #expect(samePoints(sampled, points)) }
        }
    }
}
