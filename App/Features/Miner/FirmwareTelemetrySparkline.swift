import Foundation
#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif

/// Observed samples only. A single observation is a dot, never an invented flat history.
struct FirmwareTelemetrySparkline: View {
    let values: [Double]
    let nominal: Double?

    var body: some View {
        GeometryReader { _ in
            if values.contains(where: FirmwareTelemetrySparklineGeometry.isObservation) {
                marks
            } else {
                Text("Collecting observed samples")
                    .fleetFont(.caption2)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        #if HASHFLEET_DESKTOP_ADAPTER
        .fleetCard(padding: 0, fill: FleetTheme.surface.opacity(0.65),
                   border: FleetTheme.separator.opacity(0.55), cornerRadius: 6)
        #else
        .background(FleetTheme.surface.opacity(0.65), in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(FleetTheme.separator.opacity(0.55), lineWidth: 0.75)
        }
        #endif
    }

    private var marks: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        ZStack {
            FirmwareSparklineMarks(values: values, nominal: nominal, layer: .grid)
                .stroke(FleetTheme.separator.opacity(0.4), style: .init(width: 0.5))
            FirmwareSparklineMarks(values: values, nominal: nominal, layer: .reference)
                .stroke(FleetTheme.secondary.opacity(0.75), style: .init(width: 1))
            FirmwareSparklineMarks(values: values, nominal: nominal, layer: .trend)
                .stroke(FleetTheme.accent, style: .init(width: 2, cap: .round, join: .round))
            FirmwareSparklineMarks(values: values, nominal: nominal, layer: .dots)
                .fill(FleetTheme.accent)
        }
        .desktopDecorativeArtwork()
        #else
        Canvas { context, size in
            let geometry = FirmwareTelemetrySparklineGeometry(values: values, nominal: nominal,
                                                               width: size.width, height: size.height)
            func point(_ value: SIMD2<Double>) -> CGPoint { CGPoint(x: value.x, y: value.y) }
            func path(_ runs: [[SIMD2<Double>]]) -> Path {
                var result = Path()
                for run in runs {
                    guard let first = run.first else { continue }
                    result.move(to: point(first))
                    for next in run.dropFirst() { result.addLine(to: point(next)) }
                }
                return result
            }
            context.stroke(path(geometry.grid), with: .color(FleetTheme.separator.opacity(0.4)), lineWidth: 0.5)
            if let reference = geometry.reference {
                context.stroke(path([reference]), with: .color(FleetTheme.secondary.opacity(0.75)),
                               style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            context.stroke(path(geometry.runs), with: .color(FleetTheme.accent),
                           style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            for (index, sample) in geometry.points.enumerated() {
                let radius = geometry.radius(at: index)
                let dot = CGRect(x: sample.x - radius, y: sample.y - radius, width: 2 * radius, height: 2 * radius)
                context.fill(Path(ellipseIn: dot), with: .color(FleetTheme.accent))
            }
        }
        .accessibilityHidden(true)
        #endif
    }
}

/// A single projection for SwiftUI Canvas and native desktop paths. Invalid observations
/// split the line and preserve their positions on the time axis instead of becoming zeros.
struct FirmwareTelemetrySparklineGeometry {
    private(set) var grid: [[SIMD2<Double>]] = []
    private(set) var runs: [[SIMD2<Double>]] = []
    private(set) var points: [SIMD2<Double>] = []
    private(set) var reference: [SIMD2<Double>]?

    static func isObservation(_ value: Double) -> Bool { value.isFinite && value >= 0 }

    init(values: [Double], nominal: Double?, width: Double, height: Double) {
        let inset = 6.0
        guard width.isFinite, height.isFinite, width > inset * 2, height > inset * 2 else { return }
        let validValues = values.filter(Self.isObservation)
        guard !validValues.isEmpty else { return }
        let nominal = nominal.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let scaleValues = validValues + (nominal.map { [$0] } ?? [])
        // Normalize before subtracting and padding. Even finite values at Double's upper limit fit.
        let scale = max(scaleValues.max() ?? 1, 1)
        let low = (scaleValues.min() ?? 0) / scale
        let high = (scaleValues.max() ?? 0) / scale
        let padding = max((high - low) * 0.12, 0.02)
        let lower = low - padding
        let span = high - low + 2 * padding
        let plotWidth = width - 2 * inset
        let plotHeight = height - 2 * inset
        func y(_ value: Double) -> Double {
            height - inset - plotHeight * ((value / scale - lower) / span)
        }
        func rule(_ y: Double) -> [SIMD2<Double>] { [SIMD2(inset, y), SIMD2(width - inset, y)] }

        grid = [0.25, 0.5, 0.75].map { rule(inset + plotHeight * $0) }
        reference = nominal.map { rule(y($0)) }
        var run: [SIMD2<Double>] = []
        for (index, value) in values.enumerated() {
            guard Self.isObservation(value) else {
                if !run.isEmpty { runs.append(run) }
                run = []
                continue
            }
            let x = values.count == 1 ? width / 2
                : inset + plotWidth * Double(index) / Double(values.count - 1)
            let point = SIMD2(x, y(value))
            points.append(point)
            run.append(point)
        }
        if !run.isEmpty { runs.append(run) }
    }

    func radius(at index: Int) -> Double { index == points.count - 1 ? 3 : 1.5 }
}

#if HASHFLEET_DESKTOP_ADAPTER
private struct FirmwareSparklineMarks: SwiftCrossUI.Shape {
    enum Layer { case grid, reference, trend, dots }
    let values: [Double]
    let nominal: Double?
    let layer: Layer

    func path(in rect: SwiftCrossUI.Path.Rect) -> SwiftCrossUI.Path {
        let geometry = FirmwareTelemetrySparklineGeometry(values: values, nominal: nominal,
                                                           width: rect.width, height: rect.height)
        let origin = SIMD2(rect.x, rect.y)
        if layer == .dots {
            return geometry.points.enumerated().reduce(SwiftCrossUI.Path()) { path, sample in
                path.addCircle(center: sample.element + origin, radius: geometry.radius(at: sample.offset))
            }
        }
        let runs: [[SIMD2<Double>]] = switch layer {
        case .grid: geometry.grid
        case .reference: geometry.reference.map { DesktopHistoryGeometry.dashedRuns($0, pattern: [3, 3]) } ?? []
        case .trend: geometry.runs
        case .dots: []
        }
        return runs.reduce(SwiftCrossUI.Path()) { path, run in
            guard run.count > 1, let first = run.first else { return path }
            return run.dropFirst().reduce(path.move(to: first + origin)) { $0.addLine(to: $1 + origin) }
        }
    }
}
#endif
