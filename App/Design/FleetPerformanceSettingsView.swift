#if HASHFLEET_DESKTOP_ADAPTER
import SwiftCrossUI
#else
import SwiftUI
#endif
import Foundation

public struct FleetPerformanceSettingsView: View {
    @Bindable private var monitor: FleetPerformanceMonitor
    #if HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.desktopTextScale) private var textScale
    #else
    @Environment(\.dynamicTypeSize) private var typeSize
    #endif

    public init() { monitor = .shared }

    #if HASHFLEET_DESKTOP_ADAPTER
    init(monitor: FleetPerformanceMonitor) { self.monitor = monitor }
    #endif

    private var liveMetrics: FleetPerformanceMonitor.DisplayMetrics? {
        monitor.enabled ? monitor.displayMetrics : nil
    }

    public var body: some View {
        FleetSettingsForm {
            recordingSection
            callbackSection
            #if HASHFLEET_DESKTOP_ADAPTER
            if monitor.enabled { reportsSection }
            measurementSection
            #else
            if monitor.enabled {
                reportsSection.fleetSectionFullWidth()
            }
            measurementSection.fleetSectionFullWidth()
            #endif
        }
        .fleetFont(.body)
        #if HASHFLEET_DESKTOP_ADAPTER
        .background(FleetTheme.canvas)
        #else
        .scrollContentBackground(.hidden)
        .background(FleetTheme.canvas)
        .tint(FleetTheme.accent)
        .fleetAppNavigation { $0.navigationTitle("Frame Pacing") }
        .navigationBarTitleDisplayMode(.inline)
        .fleetPerformanceScreen("Frame Pacing")
        #endif
    }

    private var recordingSection: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            #if !HASHFLEET_DESKTOP_ADAPTER
            let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
            #endif
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Frame Pacing")
                            #if HASHFLEET_DESKTOP_ADAPTER
                            .fleetOverviewID("performance.title", heading: true)
                            .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                            .fleetOverviewInk(FleetTheme.ink)
                            #else
                            .fleetFont(FleetLayout.isMac ? .largeTitle : .title, weight: .bold)
                            .tracking(-0.7)
                            .foregroundStyle(FleetTheme.ink)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("performance.title")
                            #endif
                        Text("Record callback timing as you move between screens.")
                            .fleetFont(.subheadline)
                            .fleetOverviewInk(FleetTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    #if !HASHFLEET_DESKTOP_ADAPTER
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
                    #endif
                }
                FleetSettingsRow(showsSeparator: false) {
                    #if HASHFLEET_DESKTOP_ADAPTER
                    HStack(spacing: 8) {
                        Text("Frame Pacing Diagnostics")
                            .desktopDecorativeText()
                            .fleetOverviewInk(FleetTheme.ink)
                        Spacer(minLength: 0)
                        DesktopLabeledSwitch(title: "Frame Pacing Diagnostics", id: "performance.enabled",
                                             isOn: $monitor.enabled)
                    }
                    #else
                    Toggle("Frame Pacing Diagnostics", isOn: $monitor.enabled)
                    #endif
                }
                #if !HASHFLEET_DESKTOP_ADAPTER
                .accessibilityIdentifier("performance.enabled")
                #endif
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .frame(minHeight: 44)
                #if HASHFLEET_DESKTOP_ADAPTER
                .fleetCard(padding: 0, border: FleetTheme.separator, cornerRadius: 14)
                #else
                .background(FleetTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                #endif
            }
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetCard(padding: 20, border: FleetTheme.accent.opacity(0.30), cornerRadius: 22)
            #else
            .padding(FleetLayout.isMac ? 20 : 16)
            .background { FleetWelcomeLighting(placement: .wideHero).clipShape(shape) }
            .overlay { shape.strokeBorder(FleetWelcomeLighting.amber.opacity(0.30)).allowsHitTesting(false) }
            #endif
        }
    }

    private var callbackSection: some View {
        FleetSettingsSection(surface: nil, contentInsets: EdgeInsets(), listRowInsets: EdgeInsets()) {
            let metrics = liveMetrics
            VStack(alignment: .leading, spacing: 12) {
                callbackHeader
                #if HASHFLEET_DESKTOP_ADAPTER
                DesktopAdaptiveGrid(CallbackMetric.allCases, minimumWidth: 100,
                                    columnSpacing: 8, rowSpacing: 8, maximumColumns: 3) { metric in
                    callbackMetric(metric, metrics: metrics)
                }
                .fleetOverviewID("performance.callbackMetrics")
                #else
                FleetMinerDetailGrid(maximumColumns: typeSize.isAccessibilitySize ? 1 : 3,
                                     minimumColumnWidth: 88, spacing: 8) {
                    callbackMetric(.fps, metrics: metrics)
                    callbackMetric(.p95, metrics: metrics)
                    callbackMetric(.slowGaps, metrics: metrics)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("performance.callbackMetrics")
                #endif
                detailNote(metrics.map { "Current screen: \($0.screen) · Samples \($0.totalSamples)" }
                           ?? (monitor.enabled ? "Waiting for callback samples on this screen." : "Turn on diagnostics to collect samples."),
                           identifier: "performance.currentMeasurement")
            }
            .fleetCard(padding: 14, border: FleetTheme.separator, cornerRadius: 20)
        }
    }

    private enum CallbackMetric: String, CaseIterable, Identifiable {
        case fps, p95, slowGaps
        var id: Self { self }
    }

    @ViewBuilder private func callbackMetric(
        _ metric: CallbackMetric,
        metrics: FleetPerformanceMonitor.DisplayMetrics?
    ) -> some View {
        switch metric {
        case .fps: metricTile("Callback FPS", value: metrics.map { decimal($0.callbackFPS) }, prominent: true)
        case .p95: metricTile("p95 interval", value: metrics.map { decimal($0.p95GapMs) }, unit: "ms")
        case .slowGaps: metricTile("Slow gaps", value: metrics.map { String($0.slowGapsCount) })
        }
    }

    private var callbackHeader: some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        DesktopOverviewAxis(stacked: textScale >= FleetTypography.expandedTextScale) {
            sectionHeading("Callback metrics", symbol: "waveform")
            if textScale < FleetTypography.expandedTextScale { Spacer(minLength: 0) }
            recordingStatus
        }
        #else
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
        #endif
    }

    private var recordingStatus: some View {
        HStack(spacing: 6) {
            #if !HASHFLEET_DESKTOP_ADAPTER
            Image(systemName: monitor.enabled ? "circle.fill" : "circle")
                .font(.system(size: 7, weight: .semibold))
                .foregroundStyle(monitor.enabled ? FleetTheme.positive : FleetTheme.secondary)
                .accessibilityHidden(true)
            #endif
            Text(monitor.enabled ? "Recording" : "Off")
                .fleetOverviewID("performance.recordingStatus")
                .fleetFont(.caption, weight: .semibold)
                .fleetOverviewInk(FleetTheme.ink)
        }
    }

    private func metricTile(_ title: String, value: String?, unit: String? = nil, prominent: Bool = false) -> some View {
        let reading = value.map { [$0, unit].compactMap { $0 }.joined(separator: " ") }
        return VStack(alignment: .leading, spacing: 6) {
            Text(title)
                #if HASHFLEET_DESKTOP_ADAPTER
                .desktopDecorativeText()
                #endif
                .fleetFont(.caption, weight: .medium)
                .fleetOverviewInk(FleetTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            #if HASHFLEET_DESKTOP_ADAPTER
            Text(reading ?? "—")
                .desktopTextAccessibility(id: "performance.metric.\(title)",
                                          spokenText: "\(title), \(reading ?? "No sample")")
                .fleetFont(.title2, weight: .semibold, design: .monospaced)
                .fleetOverviewInk(prominent && value != nil ? FleetTheme.accent : FleetTheme.ink)
            #else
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
            #endif
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        #if HASHFLEET_DESKTOP_ADAPTER
        .fleetCard(padding: 0, fill: FleetTheme.canvas, border: FleetTheme.separator, cornerRadius: 12)
        #else
        .background(FleetTheme.canvas, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityRepresentation {
            Text("\(title), \(reading ?? "No sample")")
        }
        #endif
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
                #if HASHFLEET_DESKTOP_ADAPTER
                Button("Reset Diagnostics") { monitor.reset() }
                    .desktopSidebarControl("Reset Diagnostics", id: "performance.reset")
                #else
                Button("Reset Diagnostics", role: .destructive) {
                    monitor.reset()
                }
                .accessibilityIdentifier("performance.reset")
                #endif
            }
        } header: {
            sectionHeading("Per-screen reports", symbol: "list.bullet.rectangle")
        } footer: {
            detailNote("Keeps up to 600 callback gaps per screen in memory. Reset clears the current session.")
        }
    }

    private var measurementSection: some View {
        FleetSettingsSection {
            measurementNote(symbol: "speedometer", title: measurementSource,
                            message: "Callback cadence measures scheduling. Rendered frames, GPU time, and dropped frames require separate measurements.")
            measurementNote(symbol: "chart.bar", title: "How to read the metrics",
                            message: "At least 95% of measured gaps are at or below p95. A slow gap exceeds 1.5× the larger of the adjacent expected intervals.")
            measurementNote(symbol: "waveform.path", title: "What can change timing",
                            message: "System refresh settings, thermal state, and background load can affect cadence. Recording also adds work.")
        } header: {
            sectionHeading("Measurement guide", symbol: "info.circle")
        } footer: {
            detailNote("Samples stay in memory on this device for the current session.")
        }
    }

    private func measurementNote(symbol: String, title: String, message: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        VStack(alignment: .leading, spacing: 3) {
            Text(title).fleetFont(.subheadline, weight: .semibold).fleetOverviewInk(FleetTheme.ink)
            detailNote(message)
        }
        .padding(.vertical, 4)
        #else
        MonitoringNoteRow(symbol: symbol, title: title, message: message)
        #endif
    }

    private var measurementSource: String {
        #if HASHFLEET_DESKTOP_ADAPTER && os(Windows)
        "WinUI dispatcher timer"
        #elseif os(macOS)
        "Main run loop timer"
        #else
        "Display-link callbacks"
        #endif
    }

    private func sectionHeading(_ title: String, symbol: String) -> some View {
        #if HASHFLEET_DESKTOP_ADAPTER
        Text(title)
            .fleetOverviewID("performance.heading.\(symbol)", heading: true)
            .fleetFont(.headline).fleetOverviewInk(FleetTheme.ink)
        #else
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
        #endif
    }

    private func detailNote(_ message: String, identifier: String? = nil) -> some View {
        detailNoteText(message, identifier: identifier)
            .fleetFont(.footnote)
            .fleetOverviewInk(FleetTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func detailNoteText(_ message: String, identifier: String?) -> some View {
        if let identifier {
            Text(message).fleetOverviewID(identifier)
        } else {
            Text(message)
        }
    }
}

private struct FleetFrameReportRow: View {
    let report: FleetPerformanceMonitor.ScreenReport
    #if !HASHFLEET_DESKTOP_ADAPTER
    @Environment(\.dynamicTypeSize) private var typeSize
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            #if HASHFLEET_DESKTOP_ADAPTER
            title
            callbackRate
            #else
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
            #endif
            Text("Avg \(decimal(report.averageFrameMs)) ms · p95 \(decimal(report.p95GapMs)) ms · Max \(decimal(report.maxGapMs)) ms")
            Text("Slow gaps \(report.slowGapsCount) · Samples \(report.totalSamples)")
        }
        .fleetFont(.caption, design: .monospaced)
        .fleetOverviewInk(FleetTheme.secondary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 3)
        #if !HASHFLEET_DESKTOP_ADAPTER
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("performance.report.\(report.screen)")
        #endif
    }

    private var title: some View {
        Text(report.screen)
            #if HASHFLEET_DESKTOP_ADAPTER
            .fleetOverviewID("performance.report.\(report.screen)")
            #endif
            .fleetFont(.headline)
            .fleetOverviewInk(FleetTheme.ink)
    }

    private var callbackRate: some View {
        Text("\(decimal(report.callbackFPS)) callback FPS")
            .fleetFont(.subheadline, weight: .semibold, design: .monospaced)
            .fleetOverviewInk(FleetTheme.accent)
    }
}

private func decimal(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(1)))
}
