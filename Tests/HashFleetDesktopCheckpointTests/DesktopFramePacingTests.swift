import Foundation
import Testing
@testable import HashFleetDesktopCompatibility
#if os(macOS)
import AppKit
import AppKitBackend
#endif

@Suite(.serialized)
@MainActor
struct DesktopFramePacingTests {
    @Test func inactiveAndDisabledIntervalsDoNotPolluteScreenReports() throws {
        let monitor = FleetPerformanceMonitor(processArguments: ["--frame-pacing"], drivesDisplayLink: false)
        let session = DesktopPerformanceSession(monitor: monitor)
        session.show("Fleet")
        #expect(monitor.enabled)
        record(1, in: monitor)
        record(1.02, in: monitor)
        #expect(monitor.displayMetrics == nil)
        monitor.setActive(true)
        record(2, in: monitor)
        record(2.02, in: monitor)
        #expect(monitor.displayMetrics?.totalSamples == 1)
        monitor.setActive(false)
        record(300, in: monitor)
        monitor.setActive(true)
        record(310, in: monitor)
        record(310.01, in: monitor)
        // The original screen publishes at most once per second. On navigation it saves
        // the latest accumulator, including the short post-resume gap but not the pause.
        #expect(monitor.displayMetrics?.totalSamples == 1)
        session.show("Network insights")
        #expect(monitor.displayMetrics == nil)
        let saved = try #require(monitor.screenReports["Fleet"])
        #expect(saved.totalSamples == 2)
        #expect(abs(saved.maxGapMs - 20) < 0.001)
        #expect(abs(saved.callbackFPS - 2 / 0.03) < 0.001)
        #expect(saved.slowGapsCount == 0)
        record(400, in: monitor)
        record(400.05, in: monitor)
        #expect(monitor.displayMetrics?.screen == "Network insights")
        #expect(monitor.displayMetrics?.slowGapsCount == 1)
        monitor.enabled = false
        record(900, in: monitor)
        session.stop()
        #expect(monitor.activeScreen == "Unknown")
        #expect(monitor.displayMetrics == nil)
        #expect(monitor.screenReports["Network insights"]?.totalSamples == 1)
        monitor.reset()
        #expect(monitor.screenReports.isEmpty)
    }

    #if os(macOS)
    @Test func workspaceRoutesOriginalPageAndRecordsMeasuredCallbacksAcrossScreens() throws {
        let resources = DesktopDemoResources()
        let monitor = FleetPerformanceMonitor(processArguments: [], drivesDisplayLink: false)
        let runtime = DesktopFleetRuntime(offline: resources)
        let harness = DesktopCompatibilityHarness(view: DesktopFleetWorkspace(runtime: runtime, performanceMonitor: monitor))
        func layout() { harness.layout(width: 1150, height: 830) }
        func press(_ id: String) throws {
            let button = try #require(find(id, in: harness.root) as? NSCustomButton)
            #expect(button.accessibilityPerformPress())
            layout()
        }
        func changeSwitch(to state: NSControl.StateValue) throws {
            let control = try #require(find("performance.enabled", in: harness.root) as? NSSwitch)
            #expect(control.accessibilityLabel() == "Frame Pacing Diagnostics")
            #expect(control.state != state)
            let action = try #require(control.action)
            control.state = state
            #expect(control.sendAction(action, to: control.target))
            layout()
        }
        func text(_ id: String) -> String? { (find(id, in: harness.root) as? NSTextField)?.stringValue }

        layout()
        #expect(monitor.activeScreen == "Fleet")
        record(1, in: monitor)
        record(1.02, in: monitor)
        #expect(monitor.screenReports.isEmpty)
        try press("dashboard.openSettings")
        try press("monitoring.performance")
        #expect(monitor.activeScreen == "Frame Pacing")
        #expect(text("performance.title") == "Frame Pacing")
        #expect(text("performance.recordingStatus") == "Off")
        #expect(find("performance.reset", in: harness.root) == nil)
        #expect(text("performance.currentScreen") == nil)
        #expect(find("performance.metric.Callback FPS", in: harness.root)?.accessibilityLabel() == "Callback FPS, No sample")
        let guide = fields(in: harness.root).map(\.stringValue)
        #expect(guide.contains("Main run loop timer"))
        #expect(guide.contains { $0.contains("Rendered frames, GPU time, and dropped frames require separate measurements.") })
        try changeSwitch(to: .on)
        #expect(text("performance.recordingStatus") == "Recording")
        #expect(text("performance.currentMeasurement") == "Waiting for callback samples on this screen.")

        record(2, in: monitor)
        record(2.02, in: monitor)
        // Deliberately exceed the nominal interval: measured callback rate cannot be hardcoded at 60.
        record(3.04, in: monitor)
        layout()
        #expect(text("performance.currentMeasurement")?.contains("Samples 2") == true)
        #expect(text("performance.currentScreen")?.contains("Frame Pacing · callback FPS") == true)
        #expect(monitor.displayMetrics?.slowGapsCount == 1)
        #expect(abs((monitor.displayMetrics?.p95GapMs ?? 0) - 1020) < 0.001)

        try press("workspace.back")
        #expect(monitor.activeScreen == "App settings")
        try press("sidebar.destination.overview")
        #expect(monitor.activeScreen == "Fleet")
        record(12.0, in: monitor)
        record(12.025, in: monitor)
        layout()
        #expect(text("performance.currentScreen")?.contains("Fleet · callback FPS") == true)
        try press("dashboard.openSettings")
        try press("monitoring.performance")
        #expect(text("performance.report.Fleet") == "Fleet")
        #expect(text("performance.report.Frame Pacing") == "Frame Pacing")
        #expect(monitor.screenReports["Fleet"]?.totalSamples == 1)

        harness.layout(width: 850, height: 720, textScale: 1.75)
        #expect(find("performance.title", in: harness.root) != nil)
        #expect(find("performance.enabled", in: harness.root) is NSSwitch)
        try press("performance.reset")
        #expect(monitor.screenReports.isEmpty)
        #expect(text("performance.report.Fleet") == nil)
        #expect(text("performance.currentScreen") == nil)
        try changeSwitch(to: .off)
        record(13, in: monitor)
        record(13.05, in: monitor)
        #expect(monitor.displayMetrics == nil)
        #expect(!harness.window.isVisible)
        #expect(resources.store.savedDevices.isEmpty)
    }

    @Test func actualMacTimerEmitsAndStopsCallbacksWithoutAMount() async throws {
        let monitor = FleetPerformanceMonitor(processArguments: ["--frame-pacing"])
        let session = DesktopPerformanceSession(monitor: monitor)
        session.show("Fixture")
        defer { session.stop() }
        #expect(monitor.displayMetrics == nil)
        monitor.setActive(true)
        let deadline = ContinuousClock.now + .seconds(2)
        while monitor.displayMetrics == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        let measured = try #require(monitor.displayMetrics)
        #expect(measured.screen == "Fixture" && measured.totalSamples >= 1)
        #expect(measured.callbackFPS > 0 && measured.averageFrameMs > 0)
        monitor.setActive(false)
        let sampleCount = monitor.accumulator.samples.count
        try await Task.sleep(for: .milliseconds(70))
        #expect(monitor.accumulator.samples.count == sampleCount)
    }

    private func find(_ identifier: String, in view: NSView) -> NSView? {
        if view.accessibilityIdentifier() == identifier { return view }
        for child in view.subviews {
            if let result = find(identifier, in: child) { return result }
        }
        return nil
    }

    private func fields(in view: NSView) -> [NSTextField] {
        (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields(in:))
    }
    #endif

    private func record(_ timestamp: Double, in monitor: FleetPerformanceMonitor) {
        let interval = 1.0 / 60
        monitor.recordFrame(timestamp: timestamp, targetTimestamp: timestamp + interval, duration: interval)
    }
}
