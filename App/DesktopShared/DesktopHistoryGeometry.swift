import Foundation
import HashFleetCore

#if HASHFLEET_DESKTOP_ADAPTER
/// Projection of the existing `FleetHistoryPlot` into normalized plot coordinates. The display
/// unit, sampled histories, gaps, scale and edge labels all come from that plot.
///
/// Normalized coordinates use x in 0...1 increasing with time and y in 0...1 increasing with
/// hashrate (0 = the domain's lower bound, 1 = its upper bound). A renderer flips y for a
/// top-left origin.
enum DesktopHistoryGeometry {
    /// The plotted domain, matching `FleetHistoryPlot`. x is the span of plotted dates; y is the
    /// focused display-unit domain (`FleetHistoryPlot.yDomain`), already in `displayUnit`.
    struct Domain: Equatable {
        let xStart: Date
        let xEnd: Date
        let yLower: Double
        let yUpper: Double

        /// A singleton time span (one plotted timestamp, or a repeated timestamp) centers x at 0.5,
        /// matching how Swift Charts centers a lone sample in its auto-inferred x-scale.
        var hasTimeSpan: Bool { xEnd > xStart }
        var hasValueSpan: Bool { yUpper > yLower }
    }

    /// One plotted sample in display units and normalized coordinates.
    struct ProjectedPoint: Equatable {
        let date: Date
        /// Hashrate in the plot's display unit (GH/s converted via `HashrateUnit.value(fromGHs:)`).
        let value: Double
        let x: Double
        let y: Double
    }

    /// One recording segment. A gap between segments is a real recording interruption and is never
    /// bridged. A single-point segment is drawn as a dot, matching `historyMarks`.
    struct ProjectedSegment: Equatable, Identifiable {
        /// The original `FleetHistorySegment.id`, preserved for stable identity.
        let id: Int
        let seriesIndex: Int
        let points: [ProjectedPoint]

        var isDot: Bool { points.count == 1 }
    }

    /// One miner's projected series, keyed by the original history id and palette index.
    struct ProjectedSeries: Equatable, Identifiable {
        let id: UUID
        let seriesIndex: Int
        let segments: [ProjectedSegment]
    }

    /// A readable edge tick for the fleet / number-first layout, matching the production
    /// `AxisMarks(values: edgeDates)` anchoring rule.
    struct Tick: Equatable {
        let date: Date
        let label: String
        let x: Double
        /// `true` reproduces `.topTrailing` (single tick, or the latest date); `false` is
        /// `.topLeading`.
        let anchorTrailing: Bool
    }

    /// The full projection consumed by `DesktopFleetHistoryPlot`.
    struct Projection: Equatable {
        let domain: Domain?
        let displayUnit: HashrateUnit
        let series: [ProjectedSeries]
        let edgeTicks: [Tick]

        var isEmpty: Bool { domain == nil }
    }

    /// The exact mapping used by both the drawn marks and the pointer's inverse x mapping.
    struct HorizontalScale {
        let minimum: Double
        let span: Double

        init(width: Double) {
            let width = width.isFinite ? max(0, width) : 0
            minimum = min(Double(FleetChartMarkStyle.xLeadingPadding), width / 2)
            span = max(0, width - minimum - Double(FleetChartMarkStyle.xTrailingPadding))
        }

        func position(for fraction: Double) -> Double { minimum + fraction * span }

        func date(at x: Double, domain: Domain) -> Date? {
            guard x.isFinite, span > 0 else { return nil }
            let fraction = min(max((x - minimum) / span, 0), 1)
            return domain.xStart.addingTimeInterval(domain.xEnd.timeIntervalSince(domain.xStart) * fraction)
        }
    }

    // MARK: - Projection

    /// Projects the production plot. Returns an empty projection (no domain) when nothing is
    /// plotted, mirroring the card's own empty state.
    static func project(_ plot: FleetHistoryPlot) -> Projection {
        let allPoints = plot.plottedHistories.flatMap(\.points)
            .filter { $0.value.isFinite && $0.value >= 0 }
        guard let xStart = allPoints.map(\.date).min(),
              let xEnd = allPoints.map(\.date).max() else {
            return Projection(domain: nil, displayUnit: plot.displayUnit, series: [], edgeTicks: [])
        }

        let unit = plot.displayUnit
        let domain = Domain(
            xStart: xStart, xEnd: xEnd,
            yLower: plot.yDomain.lowerBound, yUpper: plot.yDomain.upperBound
        )

        let series = plot.series.enumerated().map { index, chartSeries in
            ProjectedSeries(
                id: chartSeries.id,
                seriesIndex: index,
                segments: chartSeries.segments.map { segment in
                    ProjectedSegment(
                        id: segment.id,
                        seriesIndex: index,
                        points: segment.points.map { point in
                            let value = unit.value(fromGHs: point.value)
                            return ProjectedPoint(
                                date: point.date,
                                value: value,
                                x: normalizedX(point.date, in: domain),
                                y: normalizedY(value, in: domain)
                            )
                        }
                    )
                }
            )
        }

        let dates = plot.edgeDates
        let ticks = dates.map { date in
            Tick(
                date: date,
                label: date.formatted(plot.axisFormat),
                x: normalizedX(date, in: domain),
                anchorTrailing: dates.count == 1 || date == plot.lastDate
            )
        }

        return Projection(domain: domain, displayUnit: unit, series: series, edgeTicks: ticks)
    }

    // MARK: - Coordinate mapping

    /// Normalized x for a date. A zero-width time span centers at 0.5, matching Charts.
    static func normalizedX(_ date: Date, in domain: Domain) -> Double {
        guard domain.hasTimeSpan else { return 0.5 }
        let fraction = date.timeIntervalSince(domain.xStart)
            / domain.xEnd.timeIntervalSince(domain.xStart)
        return min(max(fraction, 0), 1)
    }

    /// Normalized y for a display-unit value. An out-of-domain value stays outside the plot.
    static func normalizedY(_ value: Double, in domain: Domain) -> Double {
        guard domain.hasValueSpan else { return 0.5 }
        return (value - domain.yLower) / (domain.yUpper - domain.yLower)
    }

    /// When there is no Charts axis, place a small number of evenly spaced, round-number ticks
    /// inside the same focused domain. Labels and gridlines use the same projected y positions.
    static func valueTicks(in domain: Domain, desiredIntervals: Int = 3) -> [Double] {
        let span = domain.yUpper - domain.yLower
        guard span.isFinite, span > 0, desiredIntervals > 0 else { return [] }
        let rough = span / Double(desiredIntervals)
        let magnitude = pow(10, floor(log10(rough)))
        guard magnitude.isFinite, magnitude > 0 else { return [] }
        let normalized = rough / magnitude
        let step = ([1.0, 2, 2.5, 5, 10].min(by: {
            abs($0 - normalized) < abs($1 - normalized)
        }) ?? 1) * magnitude
        guard step.isFinite, step > 0 else { return [] }
        let first = ceil(domain.yLower / step) * step
        return (0..<12).map { first + Double($0) * step }.filter { $0 <= domain.yUpper }
    }

    enum ReadingStep { case previous, next, first, last }

    /// Step between visible samples, not through a synthetic date in a recording gap.
    static func step(_ direction: ReadingStep, from selection: Date?, across dates: [Date]) -> Date? {
        switch direction {
        case .first: dates.first
        case .last: dates.last
        case .previous: selection.flatMap { date in dates.last { $0 < date } ?? dates.first } ?? dates.last
        case .next: selection.flatMap { date in dates.first { $0 > date } ?? dates.last } ?? dates.first
        }
    }

    // MARK: - Dash emulation

    /// Splits a pixel-space polyline into the drawn ("on") runs of a dash pattern. The pinned
    /// SwiftCrossUI `StrokeStyle` has no dash support, so a dashed comparison line is emulated by
    /// drawing these solid runs. An empty or all-zero pattern returns the whole polyline as one run.
    ///
    /// - Parameters:
    ///   - points: Ordered pixel points of the polyline (>= 2 to draw anything).
    ///   - pattern: Alternating on/off lengths in the same units as `points`.
    /// - Returns: A list of sub-polylines, each a solid run to stroke.
    static func dashedRuns(_ points: [SIMD2<Double>], pattern: [Double]) -> [[SIMD2<Double>]] {
        guard points.count >= 2, points.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { return [] }
        let sanitized = pattern.filter { $0.isFinite && $0 > 0 }
        guard !sanitized.isEmpty, sanitized.count == pattern.count else { return [points] }

        var runs: [[SIMD2<Double>]] = []
        var drawing = true
        var dashIndex = 0
        var remaining = sanitized[0]
        var current: [SIMD2<Double>] = [points[0]]

        for i in 1..<points.count {
            var a = points[i - 1]
            let b = points[i]
            var segmentLength = length(b - a)
            guard segmentLength.isFinite, segmentLength > 0 else { continue }

            while segmentLength > 0 {
                if remaining > segmentLength {
                    remaining -= segmentLength
                    if drawing { current.append(b) }
                    segmentLength = 0
                } else {
                    let t = remaining / segmentLength
                    let cut = a + (b - a) * t
                    if drawing {
                        current.append(cut)
                        runs.append(current)
                        current = []
                    } else {
                        current = [cut]
                    }
                    a = cut
                    segmentLength -= remaining
                    dashIndex = (dashIndex + 1) % sanitized.count
                    remaining = sanitized[dashIndex]
                    drawing.toggle()
                }
            }
        }

        if drawing && current.count >= 2 { runs.append(current) }
        return runs
    }

    private static func length(_ vector: SIMD2<Double>) -> Double {
        (vector.x * vector.x + vector.y * vector.y).squareRoot()
    }
}
#endif
