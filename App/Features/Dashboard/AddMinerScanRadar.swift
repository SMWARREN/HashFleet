//
//  AddMinerScanRadar.swift
//  HashFleet
//
//  Adapted from ShipSwift (MIT)
//  Ideas adapted from SWScanningOverlay (scan sweep) and SWRingChart (progress ring).
//

#if HASHFLEET_DESKTOP_ADAPTER
import Foundation
import SwiftCrossUI
#else
import SwiftUI
#endif

/// Pure math and formatting helpers for AddMinerScanRadar, isolated for unit testing.
enum AddMinerScanRadarModel {
    /// Returns progress fraction clamped to 0.0 ... 1.0.
    /// Returns 0.0 safely when `hostCount <= 0`.
    static func progressFraction(probedHosts: Int, hostCount: Int) -> Double {
        guard hostCount > 0 else { return 0.0 }
        let fraction = Double(probedHosts) / Double(hostCount)
        return min(max(fraction, 0.0), 1.0)
    }

    /// Primary progress text: e.g. "Checked 42 of 254 addresses"
    static func progressText(probedHosts: Int, hostCount: Int) -> String {
        "Checked \(probedHosts) of \(hostCount) addresses"
    }

    /// Candidate count badge text: e.g. "3 found" or "0 found"
    static func foundCountText(candidatesCount: Int) -> String {
        "\(candidatesCount) found"
    }

    /// Percent text for display, e.g. "45%"
    static func percentText(fraction: Double) -> String {
        let clamped = min(max(fraction, 0.0), 1.0)
        let percent = Int((clamped * 100.0).rounded())
        return "\(percent)%"
    }
}

/// Scan status and a decorative radar, with a single focus stop for the progress readout.
struct AddMinerScanRadar: View {
    let probedHosts: Int
    let hostCount: Int
    let candidatesCount: Int
    var isRescanning = false

    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var textScale
    private var usesExpandedText: Bool { textScale >= FleetTypography.expandedTextScale }
    #else
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var startDate = Date.now
    private var usesExpandedText: Bool { textSize.isAccessibilitySize }
    #endif

    // Dimensions
    private let radarSize: CGFloat = 54
    private let ringWidth: CGFloat = 3

    private var progress: Double {
        AddMinerScanRadarModel.progressFraction(probedHosts: probedHosts, hostCount: hostCount)
    }

    private var checkedText: String {
        AddMinerScanRadarModel.progressText(probedHosts: probedHosts, hostCount: hostCount)
    }

    private var foundText: String { AddMinerScanRadarModel.foundCountText(candidatesCount: candidatesCount) }

    private var phase: String { checkingLateReplies ? "Checking for late replies" : "Scanning for miners" }

    private var checkingLateReplies: Bool {
        #if HASHFLEET_DESKTOP_ADAPTER
        // The bounded desktop scanner has no separate late-reply pass.
        isRescanning
        #else
        isRescanning || (hostCount > 0 && probedHosts >= hostCount)
        #endif
    }

    private var progressSummary: String {
        "\(checkedText). \(candidatesCount) \(candidatesCount == 1 ? "miner" : "miners") found."
    }

    var body: some View {
        HStack(spacing: 11) {
            radarVisual
                .frame(width: radarSize, height: radarSize)
                #if !HASHFLEET_DESKTOP_ADAPTER
                .accessibilityHidden(true)
                #endif

            VStack(alignment: .leading, spacing: 4) {
                Text(phase)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .desktopTextAccessibility(id: "addMiner.discoveryProgress", spokenText: "\(phase). \(progressSummary)")
                    #endif
                    .fleetFont(.subheadline, weight: .semibold)
                    .fleetOverviewInk(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(checkedText)
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .desktopDecorativeText()
                    #endif
                    .fleetFont(.caption)
                    .fleetOverviewInk(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                #if HASHFLEET_DESKTOP_ADAPTER
                Text(foundText).desktopDecorativeText()
                    .fleetFont(.caption2, weight: .semibold)
                    .fleetOverviewInk(candidatesCount > 0 ? FleetTheme.positive : FleetTheme.secondary)
                #else
                Label(foundText, systemImage: candidatesCount > 0 ? "checkmark.circle.fill" : "circle.dotted")
                    .fleetFont(.caption2, weight: .semibold)
                    .foregroundStyle(candidatesCount > 0 ? FleetTheme.positive : FleetTheme.secondary)
                #endif
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !checkingLateReplies && !usesExpandedText {
                Text(AddMinerScanRadarModel.percentText(fraction: progress))
                    #if HASHFLEET_DESKTOP_ADAPTER
                    .desktopDecorativeText()
                    #endif
                    .fleetFont(.title3, weight: .semibold, design: .monospaced)
                    .fleetOverviewInk(FleetTheme.accent)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(phase)
        .accessibilityValue(progressSummary)
        .accessibilityIdentifier("addMiner.discoveryProgress")
        #endif
    }

    // MARK: - Radar Visual

    @ViewBuilder
    private var radarVisual: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        ZStack {
            Circle().fill(FleetTheme.accent.opacity(0.08)).desktopDecorativeArtwork()
            Circle().stroke(FleetTheme.separator.opacity(0.4), style: StrokeStyle(width: ringWidth))
                .desktopDecorativeArtwork()
                .frame(width: radarSize - ringWidth, height: radarSize - ringWidth)
            Circle().stroke(FleetTheme.accent.opacity(0.12), style: StrokeStyle(width: 1))
                .desktopDecorativeArtwork().frame(width: radarSize * 0.65, height: radarSize * 0.65)
            Circle().stroke(FleetTheme.accent.opacity(0.08), style: StrokeStyle(width: 1))
                .desktopDecorativeArtwork().frame(width: radarSize * 0.35, height: radarSize * 0.35)
            AddMinerProgressArc(fraction: progress)
                .stroke(FleetTheme.accent, style: StrokeStyle(width: ringWidth, cap: .round))
                .desktopDecorativeArtwork()
                .frame(width: radarSize - ringWidth, height: radarSize - ringWidth)
            AddMinerRadarSignal()
                .stroke(FleetTheme.accent, style: StrokeStyle(width: 1.7, cap: .round))
                .desktopDecorativeArtwork().frame(width: 18, height: 18)
        }
        #else
        ZStack {
            Circle().fill(FleetTheme.accent.opacity(0.08))

            // Background track
            Circle()
                .stroke(
                    FleetTheme.separator.opacity(0.4),
                    style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                )

            // Inner radar grid rings
            Circle()
                .stroke(FleetTheme.accent.opacity(0.12), lineWidth: 1)
                .frame(width: radarSize * 0.65, height: radarSize * 0.65)

            Circle()
                .stroke(FleetTheme.accent.opacity(0.08), lineWidth: 1)
                .frame(width: radarSize * 0.35, height: radarSize * 0.35)

            if !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    let elapsed = timeline.date.timeIntervalSince(startDate)
                    // 1 revolution every 2.4 seconds
                    let angle = Angle.degrees((elapsed * (360.0 / 2.4)).truncatingRemainder(dividingBy: 360.0))
                    radarSweepCone
                        .rotationEffect(angle)
                }
                .clipShape(Circle())
            }

            // Outer progress ring (trim animated with easeOut on progress changes)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    FleetTheme.accent,
                    style: StrokeStyle(lineWidth: ringWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.3), value: progress)

            Image(systemName: "wifi")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(FleetTheme.accent)
                .symbolEffect(.variableColor.iterative.reversing, isActive: !reduceMotion)
        }
        #endif
    }

    #if !HASHFLEET_DESKTOP_ADAPTER
    /// Sweeping radar cone with fading tail (angular gradient)
    private var radarSweepCone: some View {
        AngularGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .clear, location: 0.65),
                .init(color: FleetTheme.accent.opacity(0.08), location: 0.8),
                .init(color: FleetTheme.accent.opacity(0.35), location: 0.99),
                .init(color: .clear, location: 1.0)
            ],
            center: .center
        )
    }
    #endif
}

#if HASHFLEET_DESKTOP_ADAPTER
/// Native paths keep the ring determinate without the SwiftUI-only sweep and symbol effects.
private struct AddMinerProgressArc: Shape {
    let fraction: Double

    nonisolated func path(in bounds: Path.Rect) -> Path {
        let radius = min(bounds.width, bounds.height) / 2
        guard radius > 0, fraction > 0 else { return Path() }
        if fraction >= 1 { return Path().addCircle(center: bounds.center, radius: radius) }
        let turn = 2 * Double.pi
        let start = 0.75 * turn
        return Path().addArc(center: bounds.center, radius: radius, startAngle: start,
                             endAngle: (start + fraction * turn).truncatingRemainder(dividingBy: turn),
                             clockwise: true)
    }
}

private struct AddMinerRadarSignal: Shape {
    nonisolated func path(in bounds: Path.Rect) -> Path {
        let origin = SIMD2(bounds.center.x, bounds.y + bounds.height * 0.76)
        return [0.48, 0.32, 0.16].reduce(Path()) { path, scale in
            let radius = min(bounds.width, bounds.height) * scale
            let start = 1.25 * Double.pi
            return path.move(to: origin + SIMD2(cos(start), sin(start)) * radius)
                .addArc(center: origin, radius: radius, startAngle: start, endAngle: 1.75 * .pi, clockwise: true)
        }
        .addCircle(center: origin, radius: 0.45)
    }
}
#endif
