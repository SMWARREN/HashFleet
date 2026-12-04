import SwiftUI

public struct FleetPerformanceSettingsView: View {
    @Bindable private var monitor = FleetPerformanceMonitor.shared
    @Environment(\.dynamicTypeSize) private var typeSize

    public init() {}

    private var liveMetrics: FleetPerformanceMonitor.DisplayMetrics? {
        monitor.enabled ? monitor.displayMetrics : nil
    }

    public var body: some View {
        FleetSettingsForm {
            recordingSection
            callbackSection
            if monitor.enabled {
                reportsSection.fleetSectionFullWidth()
            }
            measurementSection.fleetSectionFullWidth()
        }
        .fleetFont(.body)
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .fleetAppNavigation { $0.navigationTitle("Frame Pacing") }
        .navigationBarTitleDisplayMode(.inline)
        .fleetPerformanceScreen("Frame Pacing")
    }

    private var recordingSection: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Frame Pacing")
                            .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                            .tracking(-0.7)
                            .foregroundStyle(FleetTheme.ink)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("performance.title")
                        Text("Record callback timing as you move between screens.")
                            .fleetFont(.subheadline)
                            .foregroundStyle(FleetTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "waveform.path")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(FleetTheme.accent)
                        .frame(width: 48, height: 48)
                        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 13))
                        .overlay {
                            RoundedRectangle(cornerRadius: 13)
                                .strokeBorder(FleetTheme.accent.opacity(0.35))
                                .allowsHitTesting(false)
                        }
                        .accessibilityHidden(true)
                }
                FleetSettingsRow(showsSeparator: false) {
                    Toggle("Frame Pacing Diagnostics", isOn: $monitor.enabled)
                }
                .accessibilityIdentifier("performance.enabled")
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .frame(minHeight: 44)
                .background(FleetTheme.surface, in: RoundedRectangle(cornerRadius: 14))
            }
            .padding(FleetLayout.isMac ? 20 : 16)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
        }
    }

    private var callbackSection: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            let metrics = liveMetrics
            VStack(alignment: .leading, spacing: 12) {
                callbackHeader
                FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 3,
                                     minimumColumnWidth: 88, spacing: 8) {
                    metricTile("Callback FPS", value: metrics.map { decimal($0.callbackFPS) }, prominent: true)
                    metricTile("p95 interval", value: metrics.map { decimal($0.p95GapMs) }, unit: "ms")
                    metricTile("Slow gaps", value: metrics.map { String($0.slowGapsCount) })
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("performance.callbackMetrics")
                detailNote(metrics.map { "Current screen: \($0.screen) · Samples \($0.totalSamples)" }
                           ?? (monitor.enabled ? "Waiting for callback samples on this screen." : "Turn on diagnostics to collect samples."))
                    .accessibilityIdentifier("performance.currentMeasurement")
            }
            .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 20)
        }
    }

    private var callbackHeader: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            sectionHeading("Callback metrics", symbol: "waveform")
            if !typeSize.isAccessibilitySize {
                Spacer(minLength: 0)
            }
            recordingStatus
        }
    }

    private var recordingStatus: some View {
        HStack(spacing: 6) {
            Image(systemName: monitor.enabled ? "circle.fill" : "circle")
                .font(.system(size: 7, weight: .semibold))
                .foregroundStyle(monitor.enabled ? FleetTheme.positive : FleetTheme.secondary)
                .accessibilityHidden(true)
            Text(monitor.enabled ? "Recording" : "Off")
                .fleetFont(.caption, weight: .semibold)
                .foregroundStyle(FleetTheme.ink)
                .accessibilityIdentifier("performance.recordingStatus")
        }
    }

    private func metricTile(_ title: String, value: String?, unit: String? = nil, prominent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .fleetFont(.caption, weight: .medium)
                .foregroundStyle(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value ?? "—")
                    .fleetFont(.title2, weight: .semibold, design: .monospaced)
                    .monospacedDigit()
                    .foregroundStyle(prominent && value != nil ? FleetTheme.accent : FleetTheme.ink)
                if let unit, value != nil {
                    Text(unit)
                        .fleetFont(.caption2, weight: .medium)
                        .foregroundStyle(FleetTheme.secondary)
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityRepresentation {
            Text("\(title), \(value.map { [$0, unit].compactMap { $0 }.joined(separator: " ") } ?? "No sample")")
        }
    }

    private var reportsSection: some View {
        FleetSettingsSection {
            if monitor.screenReports.isEmpty {
                detailNote("Screen reports appear as callbacks are recorded.")
            } else {
                // Explicit identity keeps rows stable while the observable dictionary updates.
                ForEach(monitor.screenReports.values.sorted { $0.screen < $1.screen }, id: \.screen) { report in
                    FleetSettingsRow { FleetFrameReportRow(report: report) }
                }
            }
            FleetSettingsRow(showsSeparator: false) {
                Button("Reset Diagnostics", role: .destructive) {
                    monitor.reset()
                }
                .accessibilityIdentifier("performance.reset")
            }
        } header: {
            sectionHeading("Per-screen reports", symbol: "list.bullet.rectangle")
        } footer: {
            detailNote("Keeps up to 600 callback gaps per screen in memory. Reset clears the current session.")
        }
    }

    private var measurementSection: some View {
        FleetSettingsSection {
            MonitoringNoteRow(symbol: "speedometer", title: measurementSource,
                              message: "Callback cadence measures scheduling. Rendered frames, GPU time, and dropped frames require separate measurements.")
            MonitoringNoteRow(symbol: "chart.bar", title: "How to read the metrics",
                              message: "At least 95% of measured gaps are at or below p95. A slow gap exceeds 1.5× the larger of the adjacent expected intervals.")
            MonitoringNoteRow(symbol: "waveform.path", title: "What can change timing",
                              message: "System refresh settings, thermal state, and background load can affect cadence. Recording also adds work.")
        } header: {
            sectionHeading("Measurement guide", symbol: "info.circle")
        } footer: {
            detailNote("Samples stay in memory on this device for the current session.")
        }
    }

    private var measurementSource: String {
        #if os(macOS)
        "Main run loop timer"
        #else
        "Display-link callbacks"
        #endif
    }

    private func sectionHeading(_ title: String, symbol: String) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(FleetTheme.accent)
                .accessibilityHidden(true)
        }
        .labelStyle(.titleAndIcon)
        .fleetFont(.headline)
        .foregroundStyle(FleetTheme.ink)
        .accessibilityAddTraits(.isHeader)
    }

    private func detailNote(_ message: String) -> some View {
        Text(message)
            .fleetFont(.footnote)
            .foregroundStyle(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct FleetFrameReportRow: View {
    let report: FleetPerformanceMonitor.ScreenReport
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    title
                    callbackRate
                }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    title
                    Spacer(minLength: 8)
                    callbackRate
                        .multilineTextAlignment(.trailing)
                }
            }
            Text("Avg \(decimal(report.averageFrameMs)) ms · p95 \(decimal(report.p95GapMs)) ms · Max \(decimal(report.maxGapMs)) ms")
            Text("Slow gaps \(report.slowGapsCount) · Samples \(report.totalSamples)")
        }
        .fleetFont(.caption, design: .monospaced)
        .foregroundStyle(FleetTheme.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("performance.report.\(report.screen)")
    }

    private var title: some View {
        Text(report.screen)
            .fleetFont(.headline)
            .foregroundStyle(FleetTheme.ink)
    }

    private var callbackRate: some View {
        Text("\(decimal(report.callbackFPS)) callback FPS")
            .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
            .foregroundStyle(FleetTheme.accent)
    }
}

private func decimal(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(1)))
}
