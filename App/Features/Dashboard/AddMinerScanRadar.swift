//
//  AddMinerScanRadar.swift
//  HashFleet
//
//  Adapted from ShipSwift (MIT)
//  Ideas adapted from SWScanningOverlay (scan sweep) and SWRingChart (progress ring).
//

import SwiftUI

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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var startDate = Date.now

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

    private var checkingLateReplies: Bool { isRescanning || (hostCount > 0 && probedHosts >= hostCount) }

    var body: some View {
        HStack(spacing: 11) {
            radarVisual
                .frame(width: radarSize, height: radarSize)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(phase)
                    .fleetFont(.subheadline, weight: .semibold)
                    .foregroundStyle(FleetTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(checkedText)
                    .fleetFont(.caption)
                    .foregroundStyle(FleetTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Label(foundText, systemImage: candidatesCount > 0 ? "checkmark.circle.fill" : "circle.dotted")
                    .fleetFont(.caption2, weight: .semibold)
                    .foregroundStyle(candidatesCount > 0 ? FleetTheme.positive : FleetTheme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !checkingLateReplies && !textSize.isAccessibilitySize {
                Text(AddMinerScanRadarModel.percentText(fraction: progress))
                    .fleetFont(.title3, weight: .semibold, design: .monospaced)
                    .foregroundStyle(FleetTheme.accent)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(phase)
        .accessibilityValue("\(checkedText). \(candidatesCount) \(candidatesCount == 1 ? "miner" : "miners") found.")
        .accessibilityIdentifier("addMiner.discoveryProgress")
    }

    // MARK: - Radar Visual

    @ViewBuilder
    private var radarVisual: some View {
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
    }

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
}
